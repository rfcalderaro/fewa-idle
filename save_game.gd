extends Node
## Salvamento simples em JSON (user://save.json).

const SAVE_PATH := "user://save.json"
const START_ACTIVE := ["Fire"]
## Aumente este numero para descartar saves antigos automaticamente (zera o jogo uma vez).
const SAVE_VERSION := 2
## BUILD: troque este texto a cada versao nova enviada (ex.: "2026-12-16-a").
## Save de outra BUILD e descartado ao abrir (local e nuvem): todo mundo comeca do zero.
const BUILD := "2026-12-19-zzf"
## Versao do codigo (aparece na abertura e em Settings). Trocar a CADA modificacao, para saber qual versao carregou no celular.
## Textos de diagnostico na tela (linha de status, botao LOG, registro na abertura). false = tela limpa.
const SHOW_DIAG := false
const APP_VERSION := "v15:722-invisible"

var data: Dictionary = {}

## Cole aqui o endereco do app web do Google Apps Script (veja google_apps_script.js). Vazio = sem nuvem.
const CLOUD_URL := "https://script.google.com/macros/s/AKfycbzZJNZxCP8fGlsC9aWLXA-NMVCFDjsQZa5bUPDbufaiwWWkFTvixIxuiCVN8746AjN0/exec"
## Codigo fixo do seu save na nuvem: sobrevive mesmo se o navegador apagar os dados. Deixe "" para gerar um por aparelho.
const FIXED_CODE := ""
## ID do cliente OAuth (Google Cloud Console > Credenciais). Vazio = sem login Google (usa so o codigo fixo).
const GOOGLE_CLIENT_ID := "235359165295-6a2pa1hu3fsoc7gvbi5dmnct5r5cvb27.apps.googleusercontent.com"
const Online := preload("online.gd")
const SESS_PATH := "user://google_session.txt"
const SESS_LS := "fewa_session"
const CODE_PATH := "user://player_code.txt"
const CODE_LS := "fewa_code"
const PUSH_EVERY := 30.0

var online: Node = null                 # conta online (Supabase): ranking
var player_code := ""
var session := ""                 # sessao da conta Google (emitida pelo Apps Script)
var account_name: String:
	get:
		return online.email if online != null else ""
var load_info := "start: new game (no save found)"
var write_info := "not written yet"
var push_ok_at := ""                # hora (HH:MM:SS) do ultimo envio CONFIRMADO pela nuvem
var push_err := ""
var cloud_status := "Cloud: not configured"
var _cloud_ready := false
var _http_get: HTTPRequest
var _http_post: HTTPRequest
var _push_pending := false
var _posting := false
var _last_push := -100.0
var _force_adopt := false
var _wait_online := false         # esperando a sessao da conta (Supabase) para buscar o save
var _retry := 0.0
var _remote_score := -1.0          # progresso do ultimo save visto na nuvem: copia mais atrasada nao sobrescreve
var _force_push := false
var _catchup_t := 0.0

func _ready() -> void:
	online = Online.new()
	add_child(online)
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("window.location.search")
		url_query = str(q) if typeof(q) == TYPE_STRING else ""
		_nocloud = url_query.contains("nocloud")
		text_mode = not url_query.contains("gfx")
	_guard_gl()
	load_game()
	jslog("load: " + load_info, true)
	_init_cloud()

## iPhone/Safari: o navegador as vezes derruba o contexto WebGL (pouca memoria, gravacao de tela, app em segundo plano).
## O Godot so mostra "WebGL context lost, please reload the page". Aqui a pagina recarrega sozinha (no maximo 6 vezes por minuto, sem o alerta bloqueante).
## Texto curto para a linha de status: tamanho do desenho e quantas vezes a tela foi redimensionada.
func gl_short() -> String:
	if not OS.has_feature("web"):
		return ""
	return str(JavaScriptBridge.eval("(function(){try{var c=document.querySelector('canvas');return c.width+'x'+c.height+' rs'+(window.fewa_rs||0);}catch(e){return '?';}})()"))

## Registro de eventos (escrito pelo JS acima): prev=true le o da abertura anterior.
func js_log(prev: bool, n: int) -> String:
	if not OS.has_feature("web"):
		return ""
	var arr := "window.fewa_prevlog" if prev else "window.fewa_logs"
	return str(JavaScriptBridge.eval("(function(){try{return (" + arr + "||[]).slice(-" + str(n) + ").join(String.fromCharCode(10));}catch(e){return ''}})()"))

func jslog(msg: String, now: bool = false) -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("try{window.fewa_fl&&fewa_fl(" + JSON.stringify(msg) + "," + ("true" if now else "false") + ")}catch(e){}")

var gl_info := ""

## Diagnostico: tamanho real do desenho (canvas), pixel ratio e atributos do contexto WebGL que o navegador deu ao jogo.
func refresh_gl_info() -> void:
	if not OS.has_feature("web"):
		return
	gl_info = str(JavaScriptBridge.eval("(function(){try{var c=document.querySelector('canvas');var g=c.getContext('webgl2');var a=g?g.getContextAttributes():{};var m=(performance&&performance.memory)?(' heap '+Math.round(performance.memory.usedJSHeapSize/1048576)+'MB'):'';return 'canvas '+c.width+'x'+c.height+' css '+c.clientWidth+'x'+c.clientHeight+' dpr '+window.devicePixelRatio+' aa '+a.antialias+' stencil '+a.stencil+' depth '+a.depth+m;}catch(e){return 'gl info error '+e;}})()"))

func _guard_gl() -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("""
(function(){
  // ---------- registro de eventos: fica no localStorage, entao sobrevive a recarga e aparece na abertura seguinte ----------
  try{
    if(!window.fewa_fl){
      var prev = [];
      try{ prev = JSON.parse(localStorage.getItem('fewa_log') || '[]'); }catch(e){}
      window.fewa_prevlog = prev;
      window.fewa_logs = [];
      var persist = function(){
        try{ localStorage.setItem('fewa_log', JSON.stringify(window.fewa_logs)); }catch(e){}
      };
      window.fewa_fl = function(m, now){
        try{
          var a = window.fewa_logs;
          var t = Math.round(performance.now() / 100) / 10;
          var s = String(m).substr(0, 150);
          var last = a.length ? a[a.length - 1] : '';
          var body = last.replace(/^[0-9.]+s /, '').replace(/ x[0-9]+$/, '');
          if(a.length && body === s){
            var mm = last.match(/ x([0-9]+)$/);
            var n = mm ? parseInt(mm[1]) + 1 : 2;
            a[a.length - 1] = t + 's ' + s + ' x' + n;
          } else {
            a.push(t + 's ' + s);
          }
          while(a.length > 40){ a.shift(); }
          if(now){ persist(); }
          else if(!window.fewa_pt){ window.fewa_pt = setTimeout(function(){ window.fewa_pt = 0; persist(); }, 400); }
        }catch(e){}
      };
      fewa_fl('page start dpr=' + window.devicePixelRatio + ' inner=' + window.innerWidth + 'x' + window.innerHeight + ' ' + navigator.userAgent.substr(0, 70), true);
      window.addEventListener('error', function(e){ fewa_fl('ERROR ' + e.message + ' @' + String(e.filename || '').split('/').pop() + ':' + e.lineno, true); });
      window.addEventListener('unhandledrejection', function(e){ fewa_fl('REJECTION ' + String(e.reason), true); });
      var ce = console.error;
      var cw = console.warn;
      console.error = function(){ try{ fewa_fl('console.error ' + Array.prototype.slice.call(arguments).join(' '), true); }catch(x){} return ce.apply(console, arguments); };
      console.warn = function(){ try{ fewa_fl('console.warn ' + Array.prototype.slice.call(arguments).join(' ')); }catch(x){} return cw.apply(console, arguments); };
      document.addEventListener('visibilitychange', function(){ fewa_fl('visibility ' + document.visibilityState, true); });
      window.addEventListener('pagehide', function(){ fewa_fl('pagehide', true); });
      window.addEventListener('pageshow', function(){ fewa_fl('pageshow', true); });
      document.addEventListener('freeze', function(){ fewa_fl('freeze', true); });
      document.addEventListener('resume', function(){ fewa_fl('resume', true); });
      window.addEventListener('resize', function(){
        var c0 = document.querySelector('canvas');
        fewa_fl('resize inner ' + window.innerWidth + 'x' + window.innerHeight + ' canvas ' + (c0 ? c0.width + 'x' + c0.height : '?'));
      });
    }
  }catch(e){}
  try{
    // o iPhone tem pixel ratio 3: a imagem do jogo (base 600 px) era desenhada em ~1170 px de largura. Limita a 1.5 (4x menos pixels, quase 1:1 com a base)
    if(!window.fewa_dpr){
      window.fewa_dpr = true;
      var d = window.devicePixelRatio || 1;
      if(d > 1.5){
        Object.defineProperty(window, 'devicePixelRatio', {get: function(){ return 1.5; }, configurable: true});
        if(window.fewa_fl){ fewa_fl('dpr capped to 1.5 (real ' + d + ')', true); }
        window.dispatchEvent(new Event('resize'));
      }
    }
  }catch(e){}
  try{
    if(!window.fewa_rsl){ window.fewa_rsl = true; window.fewa_rs = 0; window.addEventListener('resize', function(){ window.fewa_rs++; }, false); }
  }catch(e){}
  try{
    var c = document.querySelector('canvas');
    if(!c || window.fewa_gl) return;
    window.fewa_gl = true;
    // o Godot chama alert("WebGL context lost...") que BLOQUEIA a pagina: trocamos por recarga automatica silenciosa
    var _al = window.alert;
    window.alert = function(m){
      if(window.fewa_fl){ fewa_fl('ALERT ' + String(m).substr(0, 100), true); }
      if(String(m).indexOf('WebGL context lost') >= 0){ return; }
      return _al.apply(window, arguments);
    };
    // ao fechar ou recarregar a pagina, devolve a memoria grafica na hora (o iPhone demora a liberar sozinho e a proxima abertura nasce sem espaco)
    window.addEventListener('pagehide', function(){
      try{
        window.fewa_reloading = true;
        var g = c.getContext('webgl2') || c.getContext('webgl');
        if(g){ var ex = g.getExtension('WEBGL_lose_context'); if(ex){ ex.loseContext(); } }
      }catch(x){}
    }, false);
    // app em segundo plano por mais de 90 s (trocas rapidas de app/aba NAO reiniciam o jogo): devolve a memoria grafica (outra aba/icone do jogo pode abrir sem travar).
    // Ao voltar, recarrega sozinho (o progresso fica no save; o tempo fora vira ganho offline).
    var _dropT = 0;
    document.addEventListener('visibilitychange', function(){
      if(document.hidden){
        _dropT = setTimeout(function(){
          try{
            if(!document.hidden){ return; }
            if(window.fewa_signing && Date.now() < window.fewa_signing){ return; }   // entrando com o Google (a janela do login esconde o jogo): nao libera nem recarrega
            window.fewa_reloading = true;
            window.fewa_dropped = true;
            var g2 = c.getContext('webgl2') || c.getContext('webgl');
            if(g2){ var ex2 = g2.getExtension('WEBGL_lose_context'); if(ex2){ ex2.loseContext(); } }
          }catch(x){}
        }, 90000);
      }else{
        if(_dropT){ clearTimeout(_dropT); _dropT = 0; }
        if(window.fewa_dropped){ window.fewa_dropped = false; location.reload(); }
      }
    }, false);
    c.addEventListener('webglcontextrestored', function(){ if(window.fewa_fl){ fewa_fl('WEBGL CONTEXT RESTORED', true); } }, false);
    c.addEventListener('webglcontextlost', function(){
      if(window.fewa_fl){ fewa_fl('WEBGL CONTEXT LOST', true); }
      // NAO recarrega sozinho: cada recarga deixa mais memoria grafica presa no iPhone e piora o problema.
      if(window.fewa_reloading || document.getElementById('fewa_glmsg')){ return; }
      var d = document.createElement('div');
      d.id = 'fewa_glmsg';
      d.style.cssText = 'position:fixed;left:0;right:0;top:30%;margin:0 auto;width:80%;max-width:360px;padding:18px;background:#1b2233;color:#fff;font:16px sans-serif;text-align:center;border:2px solid #ffd166;border-radius:10px;z-index:99999';
      var tail = (window.FEWA_SHOWDIAG ? (window.fewa_logs || []) : []).slice(-8).join(String.fromCharCode(10)).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
      d.innerHTML = 'The graphics were paused by the phone.<br>Your progress is saved.<br><br>Wait 5 seconds, then tap Reload.<br><br><button id="fewa_glbtn" style="font:18px sans-serif;padding:10px 22px;border-radius:8px;border:0;background:#ffd166;color:#1b1405">Reload</button><pre style="text-align:left;white-space:pre-wrap;font:10px monospace;color:#aa9fc8;margin:12px 0 0">' + tail + '</pre>';
      document.body.appendChild(d);
      document.getElementById('fewa_glbtn').onclick = function(){ location.reload(); };
    }, false);
  }catch(e){}
})();
""")

# ---------- nuvem (Google Drive via Apps Script) ----------

## Nuvem ligada (true = desliga). O save local continua funcionando sempre.
const CLOUD_TEMP_OFF := false

## Modo texto: na web fica LIGADO por padrao (sem nenhum desenho proprio, so botoes e textos). Abra com ?gfx para religar os desenhos.
var text_mode := false
var gfx_on := {}                   # desenhos ja religados (modo texto liga um por vez, para achar o que derruba o WebGL)
func off(n: String) -> bool:
	return text_mode and not gfx_on.get(n, false)
var qlevel := 5                    # camadas da animacao da quest ligadas (modo de teste liga 1 a 5)
var qv_enabled := true             # modo de teste ?reveal liga a animacao da quest so no fim
var url_query := ""                # texto depois do ? no endereco (so web), usado pelos modos de teste
var _nocloud := false              # diagnostico: abrir o endereco com ?nocloud desliga a nuvem so naquela abertura

func cloud_enabled() -> bool:
	return CLOUD_URL != "" and not CLOUD_TEMP_OFF and not _nocloud

## true enquanto o jogo espera a nuvem na abertura (a tela de abertura cobre tudo e o Idle nao roda).
var loading := false
signal load_done
var _startup := true                # primeira checagem da nuvem desta abertura (sem recarregar a pagina)
var _load_t := 0.0

func _finish_loading() -> void:
	if not loading and not _startup:
		return
	loading = false
	if _startup:
		_startup = false
		load_done.emit()
const LOAD_TIMEOUT := 8.0

func _init_cloud() -> void:
	if not cloud_enabled():
		return
	loading = true
	player_code = FIXED_CODE if FIXED_CODE != "" else _load_code()
	if player_code == "":
		player_code = Crypto.new().generate_random_bytes(12).hex_encode()
		_store_code(player_code)
	_http_get = HTTPRequest.new()
	_http_get.timeout = 15.0
	_http_get.request_completed.connect(_on_pull_done)
	add_child(_http_get)
	session = ""                          # login antigo (Apps Script) removido: a conta agora e do Supabase
	_http_post = HTTPRequest.new()
	_http_post.timeout = 20.0
	_http_post.request_completed.connect(_on_push_done)
	add_child(_http_post)
	online.session_ready.connect(_on_online_ready)
	online.session_failed.connect(_on_online_failed)
	online.save_fetched.connect(_on_online_save)
	online.save_put.connect(_on_online_put)
	cloud_pull(false)

func _load_code() -> String:
	var c := ""
	if FileAccess.file_exists(CODE_PATH):
		var f := FileAccess.open(CODE_PATH, FileAccess.READ)
		if f != null:
			c = f.get_as_text().strip_edges()
	if OS.has_feature("web"):
		var ls = JavaScriptBridge.eval("(function(){try{return window.localStorage.getItem('%s')}catch(e){return null}})()" % CODE_LS)
		if typeof(ls) == TYPE_STRING and str(ls) != "":
			c = str(ls)
	return c

func _store_code(c: String) -> void:
	var f := FileAccess.open(CODE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(c)
		f.close()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try{window.localStorage.setItem('%s',%s)}catch(e){}" % [CODE_LS, JSON.stringify(c)])

## Troca o codigo deste aparelho (para continuar um save de outro aparelho) e adota o save da nuvem.
func cloud_use_code(code: String) -> void:
	var c := code.strip_edges()
	if not cloud_enabled() or c.length() < 12:
		return
	player_code = c
	_store_code(c)
	_cloud_ready = false
	cloud_pull(true)

func cloud_pull(force: bool) -> void:
	if not cloud_enabled() or _http_get == null:
		_finish_loading()
		return
	_force_adopt = force
	cloud_status = "Cloud: syncing..."
	if online != null and online.enabled() and (online.signed_in() or online.pending()):
		_wait_online = not online.signed_in()
		if online.signed_in():
			online.fetch_save()
		return
	var err: int
	if session != "":
		err = _http_get.request(CLOUD_URL, PackedStringArray(["Content-Type: text/plain"]), HTTPClient.METHOD_POST, JSON.stringify({"action": "load", "session": session}))
	else:
		err = _http_get.request("%s?code=%s" % [CLOUD_URL, player_code.uri_encode()])
	if err != OK:
		cloud_status = "Cloud: connection error (retrying)"
		_finish_loading()
		_retry = 20.0

func _on_pull_done(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var resp = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		jslog("cloud pull FAILED result %d http %d" % [result, code], true)
	_handle_pull(resp)

func _on_online_ready() -> void:
	if _wait_online:
		_wait_online = false
		online.fetch_save()

func _on_online_failed() -> void:
	# sessao da conta nao abriu: segue como anonimo (codigo do aparelho)
	if _wait_online:
		_wait_online = false
		cloud_pull(false)

func _on_online_save(found: bool, save: Dictionary) -> void:
	_handle_pull({"ok": true, "found": found, "save": save})

func _on_online_put(ok: bool) -> void:
	_handle_push(ok, "online")

func _handle_pull(resp: Variant) -> void:
	if typeof(resp) == TYPE_DICTIONARY and str(resp.get("error", "")) == "session":
		_session_expired()
		return
	if typeof(resp) != TYPE_DICTIONARY or not bool(resp.get("ok", false)):
		cloud_status = "Cloud: no connection (retrying)"
		_finish_loading()
		_retry = 20.0
		return
	if bool(resp.get("found", false)) and typeof(resp.get("save")) == TYPE_DICTIONARY:
		var remote: Dictionary = resp["save"]
		jslog("cloud pull ok: " + _brief(remote), true)
		remote_info = "remote: %s (build %s)" % [_brief(remote), str(remote.get("build", "none"))]
		if remote.has("owned") and int(remote.get("version", 0)) == SAVE_VERSION and str(remote.get("build", "")) == BUILD and (_force_adopt or is_fresh or _score(remote) > _score(data) + 0.5):
			var txt := JSON.stringify(remote)
			_write_local(txt, true)
			load_game()
			_cloud_ready = true
			cloud_status = "Cloud: save loaded"
			if Idle != null:
				Idle._process_offline()          # ganho offline do tempo em que o save ficou parado na nuvem
			save_game(true)                      # regrava com a hora de agora: esta copia passa a ser a mais recente em todos os lugares
			if _startup:
				# abertura: a tela ainda nao foi montada, entao o save da nuvem entra direto, sem recarregar a pagina
				is_fresh = false
				_finish_loading()
				return
			# o save da nuvem entrou no lugar do local: recarrega a pagina inteira (a tela de abertura fica ate la)
			if OS.has_feature("web"):
				loading = true
				_load_t = 0.0
				JavaScriptBridge.eval(RELOAD_JS)
			else:
				get_tree().reload_current_scene()
			return
	is_fresh = false
	_finish_loading()
	_cloud_ready = true
	cloud_status = "Cloud: connected" + ((" (" + account_name + ")") if google_signed_in() else "")
	_push_pending = true            # nuvem vazia ou mais antiga: envia o save local

func cloud_push_now() -> void:
	_force_push = true
	_push_pending = true
	_last_push = -100.0

func _cloud_push() -> void:
	if not _cloud_ready or _posting or _http_post == null:
		return
	var my_score := _score(data)
	if not _force_push and _remote_score > my_score + 0.5:
		# esta copia esta atrasada em relacao a nuvem (outra copia do jogo jogou mais): nao sobrescreve, busca a mais nova
		_push_pending = false
		cloud_status = "Cloud: this copy is older, not sent"
		var nowt := Time.get_ticks_msec() / 1000.0
		if nowt - _catchup_t > 30.0:
			_catchup_t = nowt
			cloud_pull(false)
		return
	_force_push = false
	_posting = true
	_push_pending = false
	_last_push = Time.get_ticks_msec() / 1000.0
	_remote_score = maxf(_remote_score, my_score)
	if online != null and online.signed_in():
		online.put_save(data)
		return
	var body := JSON.stringify({"code": player_code, "save": data})
	var err := _http_post.request(CLOUD_URL, PackedStringArray(["Content-Type: text/plain"]), HTTPClient.METHOD_POST, body)
	if err != OK:
		_posting = false
		_push_pending = true

func _on_push_done(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var resp = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS else null
	var okresp := typeof(resp) == TYPE_DICTIONARY and bool(resp.get("ok", false))
	_handle_push(result == HTTPRequest.RESULT_SUCCESS and code == 200 and okresp, "result %d http %d ok=%s" % [result, code, str(okresp)])

func _handle_push(ok: bool, err_txt: String) -> void:
	_posting = false
	if ok:
		push_ok_at = Time.get_time_string_from_system()
		push_err = ""
		cloud_status = "Cloud: saved at %s" % push_ok_at.substr(0, 5)
	else:
		push_err = err_txt
		jslog("cloud push FAILED " + push_err, true)
		cloud_status = "Cloud: save FAILED (%s), retrying" % push_err
		_push_pending = true

func _process(delta: float) -> void:
	if loading:                                   # tempo maximo de espera pela nuvem na abertura
		_load_t += delta
		if _load_t > LOAD_TIMEOUT:
			_finish_loading()
			cloud_status = "Cloud: no response (playing with the local save)"
	if not cloud_enabled():
		return
	if _retry > 0.0:
		_retry -= delta
		if _retry <= 0.0:
			cloud_pull(_force_adopt)
	if _push_pending and _cloud_ready and not _posting:
		if Time.get_ticks_msec() / 1000.0 - _last_push >= PUSH_EVERY:
			_cloud_push()

# ---------- login Google ----------

## iPhone/iPad (Safari ou Chrome): la o jogo fica limitado a poucos quadros por segundo; Android e computador usam 60 fps.
static var _ios_cached := -1
static func is_ios() -> bool:
	if _ios_cached < 0:
		_ios_cached = 0
		if OS.has_feature("web"):
			var r = JavaScriptBridge.eval("(/iPhone|iPad|iPod/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1)) ? 1 : 0")
			_ios_cached = 1 if int(r) == 1 else 0
	return _ios_cached == 1

static func default_fps() -> int:
	return 24 if is_ios() else 60

## Brilhos extras da arena (particulas, poca de luz, borda pulsante): desligados para o jogo rodar leve em todos os aparelhos.
static func light_fx() -> bool:
	return true

func google_available() -> bool:
	return online != null and online.enabled() and OS.has_feature("web")

func google_signed_in() -> bool:
	return online != null and online.signed_in()

## Entra pela pagina do Google (redirecionamento): funciona no iPhone e em qualquer navegador.
func google_sign_in() -> void:
	if not google_available():
		cloud_status = "Cloud: Google sign-in is only available in the web version with cloud save on."
		return
	save_game(true)                       # grava o progresso local antes de sair da pagina
	cloud_status = "Cloud: opening Google sign-in..."
	online.sign_in_redirect()

func google_sign_out() -> void:
	online.sign_out()
	_cloud_ready = false
	cloud_status = "Cloud: signed out of Google (using the device code)"
	cloud_pull(false)

func _session_expired() -> void:
	session = ""
	_finish_loading()
	cloud_status = "Cloud: Google session expired - sign in again"

var _last_file := -100.0

func _write_local(txt: String, urgent: bool = false) -> void:
	write_info = "writing (%d bytes)" % txt.length()
	var now := Time.get_ticks_msec() / 1000.0
	var ls_state := "-"
	# 1) web: localStorage PRIMEIRO (sincrono; e o que sobrevive quando o iPhone fecha a pagina de repente)
	if OS.has_feature("web"):
		var win = JavaScriptBridge.get_interface("window")
		if win != null:
			win.fewa_txt = txt
			var res = JavaScriptBridge.eval("(function(){try{localStorage.setItem('%s', window.fewa_txt);var b = localStorage.getItem('%s');var ok = (b !== null && b.length === window.fewa_txt.length);window.fewa_txt = null;return ok ? 'OK' : 'MISMATCH';}catch(e){window.fewa_txt = null;return 'ERROR ' + String(e).substr(0, 60);}})()" % [LS_KEY, LS_KEY])
			ls_state = str(res)
		else:
			ls_state = "NO-WINDOW"
	# 2) arquivo (IndexedDB na web e pesado: no maximo a cada 20 s, ou quando urgente)
	var file_state := "skipped"
	if not OS.has_feature("web") or urgent or now - _last_file >= 20.0:
		_last_file = now
		var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(txt)
			f.close()
			file_state = "OK"
		else:
			file_state = "FAILED"
	write_info = "localStorage %s (%d KB), file %s, last write %s" % [ls_state, txt.length() / 1024, file_state, Time.get_time_string_from_system().substr(0, 5)]

func new_game() -> void:
	data = {
		"version": SAVE_VERSION,
		"build": BUILD,
		"last_seen": Time.get_unix_time_from_system(),
		"owned": {},                 # nome -> {level, xp}
		"active": START_ACTIVE.duplicate(),
		"quest_slots": 1,
		"points": {"Fire": 0, "Air": 0, "Water": 0, "Earth": 0},  # pontos de elemento guardados
		"inventory": {},             # item unico -> quantidade
		"resources": {"wood": 0.0, "stone": 0.0, "mana": 0.0},  # recursos da base
		"building_class": {},        # indice do edificio -> classe ativa quando foi construido
		"base_level": 1,             # nivel da base (libera edificios)
		"human_wins": 0,             # batalhas vencidas contra jogadores humanos (ranking global)
		"pvp_tokens": 0,             # 1 por vitoria no PVP (serao trocados na loja)
		"upg": {},                   # upgrades da loja: id -> nivel
		"cons": {},                  # consumiveis: id -> quantidade
		"cons_armed": {},            # pocao/escudo armados para a proxima luta
		"xp_boost_until": 0.0,
		"race": "",                  # humano/orc/elfo/anao: escolhida no inicio do save
		"pvp_wins": 0,
		"pvp_losses": 0,
		"armor_owned": {},           # "set:slot" -> true (pecas ja criadas)
		"armor_equip": {},           # slot -> id do set equipado
		"pvp_log": [],               # ultimas partidas (mais recente primeiro)
		"boosts": {"Fire": 0, "Air": 0, "Water": 0, "Earth": 0},  # pontos gastos em velocidade de XP
		"ai_history": [],            # partidas IA vs IA (admin); some ao resetar o save
		"admin_on": false,
		"safe_bottom": true,
	}
	for e in GameData.BASE_ELEMENTS:
		data["owned"][e] = {"level": 1, "xp": 0.0, "guardians": 0, "pts_given": 0}

## Resumo curto de um save para diagnostico: niveis das classes e idade (segundos desde last_seen).
func _brief(d: Dictionary) -> String:
	var parts: Array = []
	var owned = d.get("owned", {})
	if typeof(owned) == TYPE_DICTIONARY:
		for k in owned:
			var o = owned[k]
			if typeof(o) == TYPE_DICTIONARY and int(o.get("level", 1)) > 1:
				parts.append("%s%d" % [str(k).substr(0, 2), int(o.get("level", 1))])
	var age := int(Time.get_unix_time_from_system() - float(d.get("last_seen", 0.0)))
	return "%s age %ds" % [" ".join(parts) if not parts.is_empty() else "L1", age]

var remote_info := "remote: not checked"

## Recarrega a pagina LIBERANDO antes o WebGL da pagina atual: sem isso o iPhone ainda segura o contexto antigo
## e a pagina nova nao consegue criar o dela ("WebGL context lost" logo depois da recarga).
const RELOAD_JS := "(function(){try{window.fewa_reloading=true;var c=document.querySelector('canvas');var g=c&&(c.getContext('webgl2')||c.getContext('webgl'));var e=g&&g.getExtension('WEBGL_lose_context');if(e){e.loseContext();}}catch(x){}setTimeout(function(){location.reload();},800);})()"

const LS_KEY := "fewa_save"

## Na web o save vai em dois lugares: arquivo (IndexedDB, assincrono) e localStorage (sincrono,
## sobrevive melhor quando o iPhone fecha a pagina). Na carga vale o mais recente.
func _read_best() -> String:
	var best := ""
	var best_t := -1.0
	var cands: Array = []
	var seen := []
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f != null:
			cands.append(["arquivo", f.get_as_text()])
		seen.append("file yes")
	else:
		seen.append("file no")
	if OS.has_feature("web"):
		var ls = JavaScriptBridge.eval("(function(){try{return window.localStorage.getItem('%s')}catch(e){return 'ERRO'}})()" % LS_KEY)
		if typeof(ls) == TYPE_STRING and str(ls) == "ERRO":
			seen.append("localStorage BLOCKED")
		elif typeof(ls) == TYPE_STRING and str(ls) != "":
			cands.append(["localStorage", str(ls)])
			seen.append("localStorage yes")
		else:
			seen.append("localStorage empty")
	var src := ""
	for c in cands:
		var p = JSON.parse_string(str(c[1]))
		if typeof(p) == TYPE_DICTIONARY and p.has("owned"):
			var t := float(p.get("last_seen", 0.0))
			seen.append("%s: %s" % [str(c[0]), _brief(p)])
			if t > best_t or (t == best_t and str(c[0]) == "localStorage"):
				best_t = t
				best = str(c[1])
				src = str(c[0])
	load_info = "loaded from %s (%s)" % [src if src != "" else "nada", ", ".join(seen)]
	return best

func load_game() -> void:
	var raw := _read_best()
	if raw == "":
		new_game()
		is_fresh = true           # nada salvo neste aparelho: a nuvem (se tiver save) tem prioridade (so em memoria, nunca vai para o arquivo)
		return
	var parsed = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("owned") \
			or int(parsed.get("version", 0)) != SAVE_VERSION \
			or str(parsed.get("build", "")) != BUILD:
		new_game()
		is_fresh = true
		save_game()
		return
	data = parsed
	data.erase("fresh")          # saves antigos gravaram esse marcador por engano: ele fazia a nuvem sobrescrever o save local a cada carga
	# uma quest por vez: saves antigos com 2 vagas ficam so com a primeira
	data["quest_slots"] = 1
	if data["active"].size() > 1:
		data["active"] = [data["active"][0]]
	# migracao: antes os guardioes eram globais; agora cada classe guarda os seus
	var old_g := int(data.get("guardians_beaten", 0))
	for cname in data["owned"]:
		if not data["owned"][cname].has("guardians"):
			data["owned"][cname]["guardians"] = old_g
	# migracao: pontos agora vem a cada 100 levels (sem retroativo para o que ja foi jogado)
	for cname in data["owned"]:
		if not data["owned"][cname].has("pts_given"):
			data["owned"][cname]["pts_given"] = int(data["owned"][cname]["level"]) / 100
	if not data.has("building_class"):
		data["building_class"] = {}
	if not data.has("resources"):
		data["resources"] = {}
	for rk in ["wood", "stone", "mana"]:
		if not data["resources"].has(rk):
			data["resources"][rk] = 0.0
	if not data.has("inventory"):
		data["inventory"] = {}
	for dk in ["upg", "cons", "cons_armed"]:
		if not data.has(dk):
			data[dk] = {}
	if not data.has("race"):
		data["race"] = ""
	if not data.has("human_wins"):
		data["human_wins"] = 0
	if not data.has("pvp_tokens"):
		data["pvp_tokens"] = 0
	for pk in ["pvp_wins", "pvp_losses"]:
		if not data.has(pk):
			data[pk] = 0
	if not data.has("pvp_log"):
		data["pvp_log"] = []
	if not data.has("armor_owned"):
		data["armor_owned"] = {}
	if not data.has("armor_equip"):
		data["armor_equip"] = {}
	if not data.has("admin_on"):
		data["admin_on"] = false
	if not data.has("safe_bottom"):
		data["safe_bottom"] = true
	if not data.has("boosts"):
		data["boosts"] = {}
	for e in GameData.BASE_ELEMENTS:
		if not data["boosts"].has(e):
			data["boosts"][e] = 0
	if not data.has("points"):
		data["points"] = {}
	for e in GameData.BASE_ELEMENTS:
		if not data["points"].has(e):
			data["points"][e] = 0

var is_fresh := false              # true so quando este aparelho ainda nao tinha save (nunca e gravado)

## Medida de progresso de um save (quests: niveis e XP). A nuvem so substitui o local se tiver MAIS progresso.
func _score(d: Dictionary) -> float:
	var t := 0.0
	var owned = d.get("owned", {})
	if typeof(owned) == TYPE_DICTIONARY:
		for k in owned:
			var o = owned[k]
			if typeof(o) == TYPE_DICTIONARY:
				t += float(o.get("level", 1)) * 1.0e9 + float(o.get("xp", 0.0))
	return t

var bad_info := ""

## Troca numeros invalidos (nan/inf) por 0, guardando o primeiro caminho encontrado (diagnostico).
func _sanitize(v: Variant, path: String) -> void:
	if typeof(v) == TYPE_DICTIONARY:
		var d: Dictionary = v
		for k in d.keys():
			var x = d[k]
			if typeof(x) == TYPE_FLOAT and (is_nan(x) or is_inf(x)):
				d[k] = 0.0
				if bad_info == "":
					bad_info = "%s.%s" % [path, str(k)]
			elif typeof(x) == TYPE_DICTIONARY or typeof(x) == TYPE_ARRAY:
				_sanitize(x, "%s.%s" % [path, str(k)])
	elif typeof(v) == TYPE_ARRAY:
		var a: Array = v
		for i in a.size():
			var x = a[i]
			if typeof(x) == TYPE_FLOAT and (is_nan(x) or is_inf(x)):
				a[i] = 0.0
				if bad_info == "":
					bad_info = "%s[%d]" % [path, i]
			elif typeof(x) == TYPE_DICTIONARY or typeof(x) == TYPE_ARRAY:
				_sanitize(x, "%s[%d]" % [path, i])

var save_calls := 0                # quantas vezes o save foi gravado nesta sessao (diagnostico)

func save_game(urgent: bool = false) -> void:
	save_calls += 1
	data["last_seen"] = Time.get_unix_time_from_system()
	var txt := JSON.stringify(data)
	# Numero invalido (nan/inf) vira "nan"/"inf" no texto: o save fica ILEGIVEL e na proxima abertura o jogo comeca do zero.
	if (txt.contains("nan") or txt.contains("inf")) and JSON.parse_string(txt) == null:
		bad_info = ""
		_sanitize(data, "data")
		txt = JSON.stringify(data)
	_write_local(txt, urgent)
	if bad_info != "":
		write_info += "  | FIXED invalid number at " + bad_info
	if cloud_enabled():
		_push_pending = true
		if urgent:
			_last_push = -100.0

## Codigo de transferencia do save (iPhone: o icone da tela inicial e o Safari NAO compartilham o save).
## Formato: "F1:<tamanho original>:<base64 do JSON comprimido>".
func export_code() -> String:
	var raw := JSON.stringify(data).to_utf8_buffer()
	var comp := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	return "F1:%d:%s" % [raw.size(), Marshalls.raw_to_base64(comp)]

## Aplica um codigo de transferencia. Retorna false se o codigo for invalido ou de outra versao do jogo.
func import_code(code: String) -> bool:
	var c := code.strip_edges().replace("\n", "").replace("\r", "").replace(" ", "")
	if not c.begins_with("F1:"):
		return false
	var parts := c.split(":", true, 2)
	if parts.size() < 3 or not str(parts[1]).is_valid_int():
		return false
	var comp := Marshalls.base64_to_raw(str(parts[2]))
	if comp.is_empty():
		return false
	var buf := comp.decompress(int(parts[1]), FileAccess.COMPRESSION_DEFLATE)
	if buf.is_empty():
		return false
	var parsed = JSON.parse_string(buf.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("owned"):
		return false
	if int(parsed.get("version", 0)) != SAVE_VERSION or str(parsed.get("build", "")) != BUILD:
		return false
	data = parsed
	save_game(true)
	return true

func reset() -> void:
	new_game()
	save_game()
