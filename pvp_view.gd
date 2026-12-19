extends VBoxContainer
const Lang := preload("lang.gd")
const BaseData := preload("base_data.gd")
const HistoryView := preload("history_view.gd")
const WebInput := preload("web_input.gd")
const BattleFx := preload("battle_fx.gd")
const RaceData := preload("race_data.gd")
const ShopData := preload("shop_data.gd")
const HeroSprite := preload("hero_sprite.gd")
const ArmorData := preload("armor_data.gd")
const Sfx := preload("sfx.gd")
const Skill3 := preload("skill3.gd")
const SpellFx := preload("spell_fx.gd")
const MatchLog := preload("match_log.gd")
## Aba PVP: duelo 1x1 por rodadas contra uma IA de teste.
## Cada rodada, os dois escolhem UMA habilidade e miram com o mouse (clicar, segurar e soltar).
## Ao confirmar, as duas acoes sao resolvidas juntas: primeiro os dashes (movimento), depois os ataques.

const PixelStyle := preload("pixel_style.gd")
const ARENA := 10.0            # lado do campo (unidades)
const MAX_ROUNDS := 25
const ARENA_FILL := 0.975         # quanto do quadro a arena ocupa (o resto e arquibancada)
const MOMENTUM := 0.35          # bonus de dano do golpe logo depois de um dash (impulso)
signal admin_requested
signal guardian_won(cname)
signal fusion_won(cname, seq)
signal back_to_quests
const AURA_R := 2.4              # alcance da aura (skill 3 "Aura")
const AURA_DMG := 55.0
const HERO_R := 0.45
const HERO_SEP := 1.0           # distancia minima entre os centros dos dois herois: os corpos nunca se sobrepoem
var _hlast: Array = [Vector2.ZERO, Vector2.ZERO]       # ultima posicao desenhada de cada heroi (animacao de passos)
var _ai_busy := false                                  # a IA esta pensando (em fatias, sem travar a tela)
var _battle_tok := 0                                    # muda a cada luta: descarta jogadas pensadas para uma luta antiga
var _slice_t0 := 0
var _fast_plan := false              # IA vs IA: planeja com menos amostras/mira e fatias maiores (a tela esta parada pensando)
var _zones: Array = []                                 # zonas de chao da skill 3 {c, r, owner, left, col}
var _token_n := 1
var _token_won := false                                # ganhou token nesta luta
var _hmv: Array = [0.0, 0.0]                           # ate quando o heroi conta como "andando"
## Arena sorteada a cada partida: formato (poligono convexo em unidades 0..10), pilares e furos.
var _poly: PackedVector2Array = PackedVector2Array()   # vazio = circulo
var _obs: Array = []                                   # pilares (x, y, raio)
var _pits: Array = []                                  # furos (x, y, raio): bloqueiam como pilares
var _spawns: Array = [Vector2(5.0, 8.4), Vector2(5.0, 1.6)]
var _arena_name: String = ""
# Passivos dos elementos basicos (proporcionais a composicao da classe)
const FIRE_DEALT := 0.25
const FIRE_TAKEN := 0.20
const WATER_HEAL := 0.04        # da vida maxima por rodada
const WATER_DEALT := -0.15
const EARTH_TAKEN := -0.25
const EARTH_DEALT := -0.20
const EARTH_DASH := -0.15
const AIR_BREAK := 0.20         # dano extra recebido pelo alvo na rodada seguinte
const AIR_TAKEN := 0.15
const AIR_DASH := 0.25
const AI_DMG_MULT := 1.0        # bonus de dano da IA (1.0 = justo)
const HP_MAX := 800.0
const PLAN_TIME := 5.0        # segundos para escolher e jogar; sem jogada, passa a vez
const ATK := 250.0             # dano = ATK x % da habilidade
const STATUS_R := 1.5
const NSLOT := 4          # 0 stun, 1 dash, 2 ultimate, 3 habilidade unica (so classes de fusao)
const UNIQ := 3
const SHOW_CAST_TAG := false   # etiqueta com o nome da classe junto ao feitico (desligada)
const ULT_R := 2.6
## 10 formatos de ultimate. Cada classe tem um fixo (pelo nome). Quanto mais dificil de acertar, maior o multiplicador de dano.
const ULT_PATS := [
	{"id": "big", "name": "Mega Blast", "mult": 0.65},   # area enorme: facil de acertar, dano baixo
	{"id": "blast", "name": "Blast", "mult": 1.0},        # area padrao
	{"id": "pin", "name": "Pinpoint", "mult": 2.2},       # area minuscula: acertar e dificil, dano enorme
	{"id": "nova", "name": "Nova", "mult": 1.2},          # explosao saindo do proprio heroi
	{"id": "ring", "name": "Ring", "mult": 1.5},          # anel ao redor do heroi (dentro dele e seguro)
	{"id": "beam", "name": "Beam", "mult": 1.7},          # raio fino e longo na direcao da mira
	{"id": "wall", "name": "Wall", "mult": 0.85},         # barra larga atravessada na mira
	{"id": "cross", "name": "Cross", "mult": 1.4},        # duas linhas em cruz na mira
	{"id": "cone", "name": "Cone", "mult": 1.0},          # leque a partir do heroi
	{"id": "volley", "name": "Volley", "mult": 1.3},      # 3 impactos pequenos em triangulo
]
const DOT_DMG := 20.0
const DOTS := ["Burn", "Poison", "Bleed"]
const TURN_LOSS := ["Stun", "Paralysis", "Sleep", "Fear", "Confusion", "Freeze", "Petrify"]   # tiram o turno: sempre 1 round
const BLOCKS := ["Stun", "Paralysis", "Sleep"]   # perdem a acao da rodada
const SEG_DASH := 0.5           # duracao da animacao de cada dash
const SEG_CAST := 0.9           # duracao da animacao de cada magia (uma por vez)
const DMG_T := 1.0              # fase final: o dano dos dois lados aparece junto
const OBS_SCALE := 0.46         # obstacle size (pillars and pits); lower = smaller
const OBS_HP := 300.0           # vida dos pilares
const OBS_DMG_MULT := 0.5       # dano do feitico no pilar = dano base * isto
const BOOM_R := 1.6             # raio da explosao de um pilar
const BOOM_DMG := 90.0
const PUSH_DIST := 2.6
const GEYSER_R := 1.5            # lava: raio da erupcao marcada no chao
const GEYSER_DMG := 60.0
const WIND_DIST := 0.9           # ar: quanto o vento empurra os dois lutadores por rodada
const ICE_DASH := 1.3            # gelo: dashes 30% mais longos
const QUAKE_LEN := 2.4           # terra: meio comprimento do muro de tremor marcado no chao
const QUAKE_HALF := 0.5          # terra: meia largura do muro de tremor
const QUAKE_DMG := 60.0          # terra: dano a quem termina a rodada em cima do muro
const OBS_CAP := 7               # terra: maximo de pilares na arena (as pedras que sobem somam ate aqui)
const SAND_HALF := 0.65          # terra: meia largura da faixa de areia lenta
const SAND_DASH := 0.6           # terra: dash 40% mais curto para quem comeca a rodada dentro da faixa
const SLIDE_DIST := 3.2          # um pilar atingido por uma magia desliza esta distancia (x1.5 com ultimate)
const IMPACT_DMG := 150.0        # dano que o pilar leva ao bater numa parede, noutro pilar/furo ou num heroi
const IMPACT_HERO := 35.0        # dano no heroi atingido por um pilar que nao explodiu
const OBS_ELS := ["fire", "water", "earth", "air"]
const OBS_COL := {"fire": Color("#e8742a"), "water": Color("#3f9be8"), "earth": Color("#8c7a5e"), "air": Color("#bfe9e3")}
const OBS_NAME := {"fire": "fire", "water": "water", "earth": "earth", "air": "air"}
const COL_TYPE := {
	"DASH": Color("#4fd1ff"), "STUN": Color("#ffd23f"),
	"STATUS": Color("#d36bff"), "ULTIMATE": Color("#ff5a3c"),
}
const TYPE_LABEL := {"DASH": "Dash", "STUN": "Stun", "STATUS": "Status", "ULTIMATE": "Ultimate"}

enum { PLAN, RESOLVE, OVER }

var _state: int = PLAN
var _started: bool = false
## Ultimate: sem recarga fixa. Carrega com o dano causado e recebido (em % da vida maxima) e um pouco por rodada.
const ULT_NEED := 80.0
const ULT_DEALT_K := 0.8          # carga por 1% da vida do rival tirada
const ULT_TAKEN_K := 1.2          # carga por 1% da propria vida perdida (quem apanha carrega mais)
const ULT_PASSIVE := 6.0          # carga por rodada
const ULT_ROUND := 2          # a ultimate so pode ser usada a partir deste round
var _round: int = 1
var _f: Array = []                 # [jogador, IA]
var _vis: Array = [Vector2.ZERO, Vector2.ZERO]
var _hp_shown: Array = [HP_MAX, HP_MAX]
var _sel: int = -1
var _aim: Vector2 = Vector2.ZERO
var _planned: bool = false
var _plan_t: float = PLAN_TIME
var _drag: bool = false
var _t: float = 0.0
var _impact_done: bool = false
var _seq: Array = []                 # linha do tempo da rodada (uma acao por vez)
var _t_dmg: float = 0.0
var _t_end: float = 0.0
var _obs_el: Array = []              # elemento de cada pilar
var _obs_grp: Array = []             # grupo da parede de elemento (-1 = pilar comum)
var _walls: Dictionary = {}          # grupo -> {"dir": Vector2, "t0": float}
var _wall_n: int = 0
var _obs_hp: Array = []              # vida de cada pilar (paralelo a _obs)
var _geyser: Vector2 = Vector2.INF   # lava: onde a erupcao acontece no fim da rodada
var _wind: Vector2 = Vector2.ZERO    # ar: empurrao do vento no fim da rodada
var _quake_c: Vector2 = Vector2.INF  # terra: centro do muro de tremor desta rodada (INF = sem muro)
var _quake_d: Vector2 = Vector2.ZERO # terra: direcao do muro
var _sand_c: Vector2 = Vector2(5, 5) # terra: ponto central da faixa de areia lenta
var _sand_d: Vector2 = Vector2.ZERO  # terra: direcao da faixa (ZERO = sem faixa)
var _obs_hp_max: float = OBS_HP
var _obs_off: Array = []             # deslocamento visual de cada pilar (some rapido: efeito de deslize)
var _clip_hit: int = -1              # indice do obstaculo que barrou o ultimo _clip_path
var _fx = BattleFx.new()             # efeitos visuais (chao, particulas, auras)
var _fx_dash_done: bool = false
var _res: Dictionary = {}
var _log: Array[String] = []
var _result_text: String = ""

var _head: Label
var _nav_btn: Button
var _arena_box: Control
var _nav_panel: VBoxContainer
var _nav_stack: Array = []       # caminho de classes escolhido no admin (basica, tier 1, tier 2 ...)
var _spectate: bool = false         # modo admin: IA vs IA
var _auto_t: float = 0.0
var _cont: bool = false              # IA vs IA continuo: inicia a proxima partida sozinho
var _cont_t: float = 0.0
var _cont_chk: CheckButton
const SPEC_SPEEDS := [1.0, 2.0, 4.0, 6.0, 10.0, 16.0]      # velocidades da batalha no IA vs IA (botao); comeca em x4
var _spec_i := 2
var _spec_btn: Button
var _spec_run: bool = false          # IA vs IA: partida em andamento (false = so preparada)
var _prep: Button
var _score_lbl: Label
var _score_row: HBoxContainer
var _top_row: HBoxContainer
var _txt: Control
var _stands: Control
var _texts: Array = []
var _score := {"pvp": [0, 0, 0], "spec": [0, 0, 0]}   # [vitorias do 1o, vitorias do 2o, empates]
var _stall: int = 0                 # rodadas seguidas sem ninguem causar dano
var _skill_row: Control
var _row_top: HBoxContainer
var _row_bot: HBoxContainer
var _layout4 := -1
var _pick_row: Control
var _admin_ui := false                    # modo admin (liberado em Settings): mostra Admin / Reset / escolha de rival
var _adm_btn: Button
var _reset_btn: Button
var _player_id: String = ""         # classe do jogador na luta atual
var _enemy_pick: String = ""       # vazio = aleatorio (mesmo tier)
var _bar_e: ProgressBar
var _bar_p: ProgressBar
var _lbl_e: Label
var _lbl_p: Label
var _nat_e: Label
var _nat_p: Label
var _arena: Control
var _log_lbl: Label
var _skill_btns: Array[Button] = []
var _confirm: Button
var _btn_player: Button
var _human_opp: Dictionary = {}           # oponente real encontrado na fila (build dele, controlada pela IA ate a sincronizacao ao vivo)
var _match_note := ""
var _q_on := false                        # procurando oponente
var _q_t := 0.0
var _q_poll := 0.0
const Q_TIMEOUT := 20.0                   # sem jogador nesse tempo: luta contra a IA
const Q_POLL_EVERY := 2.0
var _guard: Dictionary = {}           # luta de guardiao em andamento ({} = PVP normal)
var _guard_fresh: bool = false
const BOSS_NAMES := {
	"Fire": ["Balthazar", "Ember Spirit", "Cinderlord", "Pyrrhos", "Ignarok", "Scorchmaw", "Vulkanor", "Emberwraith", "Magmus", "Ashen King", "Infernus", "Solaris"],
	"Water": ["Leviathan", "Tidecaller", "Nerezza", "Abyssal Maw", "Krakenor", "Frostfin", "Marisol", "Deepwarden", "Thalassa", "Brinelord", "Undine", "Maelstrom"],
	"Earth": ["Gorrundal", "Stonebreaker", "Terrax", "Mountain Sage", "Ironroot", "Baldur Stonefist", "Golemor", "Quakehorn", "Grumhild", "Obsidius", "Cragmaw", "Dolmen"],
	"Air": ["Zephyros", "Stormcaller", "Aeolus", "Skyrend", "Tempestra", "Gale Warden", "Cirrus", "Thundrak", "Whisperwind", "Nimbus", "Aerion", "Squall King"],
}
var _hp_ghost: Array = [HP_MAX, HP_MAX]   # faixa branca que desce devagar atras da vida
var _ghost_delay: float = 0.0
var _hitstop: float = 0.0
var _zoom_k: float = 0.0                 # intensidade do mini zoom (0..1), decai sozinha
var _zoom_rate: float = 3.0              # velocidade do decaimento
var _zoom_max: float = 0.08              # zoom maximo (fracao) quando _zoom_k = 1
var _zoom_focus: Vector2 = Vector2(5.0, 5.0)   # ponto da arena (unidades) para onde o zoom puxa
var _punch: float = 0.0                   # soco de zoom na arena (Ultimate / explosao)
var _wait_start: bool = false             # PVP just opened: waits for the "Start fight" button
var _intro_t: float = 0.0                 # entrada dramatica do guardiao
const INTRO_TOTAL := 2.4
var _scr_flash: float = 0.0               # clarao de tela (vitoria / fusao)
var _idle_acc: float = 0.0
var _win_rain: bool = false
var _theme: String = "sand"
var _skill_ics: Array = []
var _sdrag: int = -1                      # habilidade sendo arrastada do botao ate o campo
var _px: float = 30.0
var _off: Vector2 = Vector2.ZERO

## Liga/desliga os controles de admin da tela de PVP.
func set_admin(on: bool) -> void:
	_admin_ui = on
	if _adm_btn != null:
		_adm_btn.visible = on
	if _reset_btn != null:
		_reset_btn.visible = on
	if _pick_row != null:
		_pick_row.visible = on and not _spectate and _guard.is_empty()
	if not on:
		_enemy_pick = ""

func _ready() -> void:
	if SaveGame.online != null:
		SaveGame.online.queue_state.connect(_on_queue_state)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 2)
	visible = false
	resized.connect(_queue_fit)
	_head = Label.new()
	_head.add_theme_font_size_override("font_size", 18)
	_head.add_theme_color_override("font_color", Color("#ffd166"))
	_head.clip_text = true
	_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head_row := HBoxContainer.new()
	add_child(head_row)
	head_row.add_child(_head)
	var adm := Button.new()
	adm.text = "Admin"
	adm.add_theme_font_size_override("font_size", 19)
	adm.pressed.connect(func(): admin_requested.emit())
	head_row.add_child(adm)
	_adm_btn = adm
	adm.visible = false
	_score_lbl = Label.new()
	_score_lbl.add_theme_font_size_override("font_size", 20)
	_score_lbl.add_theme_color_override("font_color", Color("#c6b3ee"))
	_outline(_score_lbl)
	_score_lbl.clip_text = true
	_score_lbl.custom_minimum_size = Vector2(0, 22)
	_score_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var score_row := HBoxContainer.new()
	_score_row = score_row
	add_child(score_row)
	score_row.add_child(_score_lbl)
	var reset_btn := Button.new()
	reset_btn.text = "Reset"
	reset_btn.add_theme_font_size_override("font_size", 17)
	reset_btn.pressed.connect(_on_reset_score)
	score_row.add_child(reset_btn)
	_reset_btn = reset_btn
	reset_btn.visible = false
	_cont_chk = CheckButton.new()
	_cont_chk.text = "Continuous"
	_cont_chk.add_theme_font_size_override("font_size", 19)
	_cont_chk.toggled.connect(func(on: bool):
		_cont = on
		_cont_t = 0.0
		if on and _spectate and _state == PLAN and not _spec_run:
			_spec_run = true
			_plan_t = PLAN_TIME
		_refresh_ui())
	score_row.add_child(_cont_chk)
	_spec_btn = Button.new()
	_spec_btn.add_theme_font_size_override("font_size", 19)
	_spec_btn.custom_minimum_size = Vector2(0, 40)
	_spec_btn.text = "Speed x4"
	_spec_btn.visible = false
	_spec_btn.pressed.connect(func():
		_spec_i = (_spec_i + 1) % SPEC_SPEEDS.size()
		_spec_btn.text = "Speed x%d" % int(SPEC_SPEEDS[_spec_i]))
	score_row.add_child(_spec_btn)
	var pick_row := VBoxContainer.new()
	pick_row.add_theme_constant_override("separation", 4)
	add_child(pick_row)
	_pick_row = pick_row
	# admin: "Select class" abre 4 botoes de elemento + 1 botao de resultado (vazio e desativado no comeco).
	# Cada elemento desce um tier (1o = basica, 2o = tier 1 ...); tocar no resultado luta contra essa classe.
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	_top_row = top_row
	pick_row.add_child(top_row)
	var sel_btn := Button.new()
	sel_btn.text = "Select class"
	sel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sel_btn.custom_minimum_size = Vector2(0, 34)
	sel_btn.add_theme_font_size_override("font_size", 17)
	sel_btn.pressed.connect(func():
		_nav_stack.clear()
		_nav_update()
		_nav_panel.visible = not _nav_panel.visible)
	top_row.add_child(sel_btn)
	var rnd_btn := Button.new()
	rnd_btn.text = "Random"
	rnd_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rnd_btn.custom_minimum_size = Vector2(0, 34)
	rnd_btn.add_theme_font_size_override("font_size", 17)
	rnd_btn.pressed.connect(func():
		_nav_stack.clear()
		_nav_update()
		_nav_panel.visible = false
		_select_enemy(""))   # admin: sorteia outra classe (qualquer tier) e recomeca a luta
	top_row.add_child(rnd_btn)
	_nav_panel = VBoxContainer.new()
	_nav_panel.add_theme_constant_override("separation", 4)
	_nav_panel.visible = false
	pick_row.add_child(_nav_panel)
	var el_row := HBoxContainer.new()
	el_row.add_theme_constant_override("separation", 6)
	_nav_panel.add_child(el_row)
	for el in GameData.BASE_ELEMENTS:
		var eb := Button.new()
		eb.text = el
		eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eb.custom_minimum_size = Vector2(0, 42)
		eb.add_theme_font_size_override("font_size", 19)
		_outline(eb, 2)
		eb.pressed.connect(_nav_pick.bind(el))
		el_row.add_child(eb)
	_nav_btn = Button.new()
	_nav_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nav_btn.custom_minimum_size = Vector2(0, 42)
	_nav_btn.add_theme_font_size_override("font_size", 19)
	_nav_btn.clip_text = true
	_nav_btn.pressed.connect(_nav_fight)
	_nav_panel.add_child(_nav_btn)
	_nav_update()
	_lbl_e = Label.new()
	_lbl_e.add_theme_font_size_override("font_size", 20)
	_outline(_lbl_e)
	_lbl_e.clip_text = true
	_lbl_e.custom_minimum_size = Vector2(0, 27)       # altura fixa: o texto nunca muda o tamanho da arena
	add_child(_lbl_e)
	_nat_e = Label.new()
	_nat_e.add_theme_font_size_override("font_size", 15)
	_nat_e.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))
	_outline(_nat_e)
	_nat_e.clip_text = true
	_nat_e.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_nat_e.custom_minimum_size = Vector2(0, 40)
	add_child(_nat_e)
	_bar_e = _make_bar(Color("#e5484d"))
	_bar_e.visible = false          # a vida agora e uma barrinha em cima do heroi
	add_child(_bar_e)
	# a caixa e um Control comum (nao Container): assim a escala do campo (esticado na largura) nao e zerada pelo layout
	_arena_box = Control.new()
	_arena_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_arena_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arena_box.custom_minimum_size = Vector2(200, 300)
	add_child(_arena_box)
	_arena = Control.new()
	_arena.size = Vector2(200, 300)
	_arena.clip_contents = true
	_arena.draw.connect(_on_arena_draw)
	_arena.gui_input.connect(_on_arena_input)
	_arena_box.add_child(_arena)
	_stands = Control.new()
	_stands.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stands.show_behind_parent = true
	_stands.draw.connect(_on_stands_draw)
	_arena.add_child(_stands)
	_stands.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	PixelStyle.filter_rect(_arena)      # pixeliza so o campo; o texto fica nitido
	_txt = Control.new()
	_txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_txt.draw.connect(_on_text_draw)
	_arena.add_child(_txt)
	_txt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arena.draw.connect(func(): _txt.queue_redraw())
	_lbl_p = Label.new()
	_lbl_p.add_theme_font_size_override("font_size", 20)
	_outline(_lbl_p)
	_lbl_p.clip_text = true
	_lbl_p.custom_minimum_size = Vector2(0, 27)
	add_child(_lbl_p)
	_nat_p = Label.new()
	_nat_p.add_theme_font_size_override("font_size", 15)
	_nat_p.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))
	_outline(_nat_p)
	_nat_p.clip_text = true
	_nat_p.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_nat_p.custom_minimum_size = Vector2(0, 40)
	add_child(_nat_p)
	_bar_p = _make_bar(Color("#3ecf8e"))
	_bar_p.visible = false
	add_child(_bar_p)
	_log_lbl = Label.new()
	_log_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_lbl.add_theme_font_size_override("font_size", 18)
	_log_lbl.add_theme_color_override("font_color", Color("#e4e9f5"))
	_outline(_log_lbl)
	_log_lbl.clip_text = true            # altura fixa: o campo nao muda de tamanho durante a luta
	_log_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_log_lbl.custom_minimum_size = Vector2(0, 0)
	_log_lbl.visible = false             # o log agora aparece por cima da arena (mais espaco para o campo)
	add_child(_log_lbl)
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	_skill_row = row
	var row_top := HBoxContainer.new()
	row_top.add_theme_constant_override("separation", 8)
	row.add_child(row_top)
	_row_top = row_top
	_row_bot = HBoxContainer.new()
	_row_bot.add_theme_constant_override("separation", 8)
	_row_bot.visible = false
	row.add_child(_row_bot)
	for i in NSLOT:
		var b := Button.new()
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 84)
		b.add_theme_font_size_override("font_size", 16)
		_outline(b, 2)
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.pressed.connect(_on_skill_pressed.bind(i))
		b.button_down.connect(_on_skill_down.bind(i))
		row_top.add_child(b)
		if i == UNIQ:
			b.visible = false
		_skill_btns.append(b)
		var ic := Control.new()
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ic)
		ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ic.draw.connect(_draw_skill_ic.bind(ic, i))
		_skill_ics.append(ic)
	_prep = Button.new()
	_prep.text = "1) Prepare next match"
	_prep.custom_minimum_size = Vector2(0, 40)
	_prep.add_theme_font_size_override("font_size", 21)
	_outline(_prep, 2)
	_prep.pressed.connect(_on_prepare)
	_prep.visible = false
	add_child(_prep)
	_confirm = Button.new()
	_confirm.custom_minimum_size = Vector2(0, 42)
	_confirm.add_theme_font_size_override("font_size", 21)
	_outline(_confirm, 2)
	_confirm.pressed.connect(_on_confirm)
	add_child(_confirm)
	_btn_player = Button.new()
	_btn_player.text = "PVP vs Player"
	_btn_player.custom_minimum_size = Vector2(0, 42)
	_btn_player.add_theme_font_size_override("font_size", 21)
	_outline(_btn_player, 2)
	_btn_player.pressed.connect(_on_vs_player)
	_btn_player.visible = false
	add_child(_btn_player)

func _outline(c: Control, size: int = 3) -> void:
	c.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	c.add_theme_constant_override("outline_size", size)

func _make_bar(col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 14)
	var fill := StyleBoxFlat.new()
	fill.bg_color = col
	fill.set_corner_radius_all(0)
	var back := StyleBoxFlat.new()
	back.bg_color = Color("#2e2446")
	back.set_corner_radius_all(0)
	pb.add_theme_stylebox_override("fill", fill)
	pb.add_theme_stylebox_override("background", back)
	pb.max_value = HP_MAX
	pb.value = HP_MAX
	return pb

## Chamado quando a aba PVP e aberta: comeca uma luta nova se nao houver uma em andamento.
## Admin: cada toque num elemento desce um tier na arvore de classes; o botao de baixo mostra o resultado atual.
func _nav_pick(el: String) -> void:
	var nxt := ""
	if _nav_stack.is_empty():
		nxt = el
	else:
		nxt = GameData.fuse_result(str(_nav_stack[_nav_stack.size() - 1]), el)
	if nxt == "" or not GameData.classes.has(nxt):
		return                       # ja esta no ultimo tier
	_nav_stack.append(nxt)
	_nav_update()

func _nav_fight() -> void:
	if _nav_stack.is_empty():
		return
	var cur := str(_nav_stack[_nav_stack.size() - 1])
	_nav_stack.clear()
	_nav_update()
	_nav_panel.visible = false
	_select_enemy(cur)

func _nav_update() -> void:
	if _nav_btn == null:
		return
	if _nav_stack.is_empty():
		_nav_btn.text = ""
		_nav_btn.disabled = true
		return
	var cur := str(_nav_stack[_nav_stack.size() - 1])
	var tier := int((GameData.classes[cur] as Dictionary)["tier"])
	_nav_btn.text = "%s (T%d)" % [cur, tier]
	_nav_btn.disabled = false

func _select_enemy(cname: String) -> void:
	_enemy_pick = cname
	_start_battle()
	_refresh_ui()

## Modo admin: duas IAs de classes aleatorias lutam sozinhas; um clique inicia a proxima partida.
func _on_reset_score() -> void:
	_score["spec" if _spectate else "pvp"] = [0, 0, 0]
	_refresh_ui()

func _on_prepare() -> void:
	_spec_run = false
	_start_battle()
	_fit_key = Vector3.ZERO
	_refresh_ui()

func start_spectate() -> void:
	_spectate = true
	_spec_run = false
	_fit_key = Vector3.ZERO
	_queue_fit()
	_start_battle()
	_refresh_ui()

func is_spectating() -> bool:
	return _spectate

## Encerra o IA vs IA e volta ao PVP normal.
func stop_spectate() -> void:
	_spectate = false
	_started = false
	_spec_run = false
	on_shown()

func _who(i: int) -> String:
	if _spectate:
		return "AI %d" % (i + 1)
	if not _guard.is_empty():
		return "You" if i == 0 else "Guardian"
	return "You" if i == 0 else "AI"

## O campo tem tamanho travado: e calculado so quando a janela ou o modo mudam, nunca durante a luta.
var _fit_key: Vector3 = Vector3.ZERO
var _fit_pending: bool = false

func _queue_fit() -> void:
	if _fit_pending:
		return
	_fit_pending = true
	call_deferred("_fit_arena")

func _fit_arena() -> void:
	_fit_pending = false
	if _arena == null or not is_visible_in_tree() or size.y < 150.0:
		return
	var key := Vector3(roundf(size.x), roundf(size.y), (1.0 if _spectate else 0.0) + (2.0 if _nat_e.visible else 0.0) + (4.0 if _nat_p.visible else 0.0))
	if key == _fit_key:
		return
	_fit_key = key
	var others := get_combined_minimum_size().y - _arena_box.custom_minimum_size.y
	var side := clampf(size.y - others - 6.0, 170.0, maxf(170.0, size.x))
	# o campo e quadrado; se sobra largura, ele e esticado na horizontal (fica oval/largo) para aproveitar o espaco
	var k := clampf(size.x / side, 1.0, 1.15)
	_arena_box.custom_minimum_size = Vector2(0, side)
	_arena.pivot_offset = Vector2.ZERO
	_arena.size = Vector2(side, side)
	_arena.scale = Vector2(k, 1.0)
	_arena.position = Vector2(maxf(0.0, (size.x - side * k) * 0.5), 0.0)
	_arena.queue_redraw()

func on_shown() -> void:
	_fit_key = Vector3.ZERO
	_queue_fit()
	if GameData.classes.is_empty():
		_started = false
		_f = []
		_arena.queue_redraw()
		return
	if _spectate and _started:
		_refresh_ui()                    # IA vs IA segue de onde parou (so termina em "Stop AI vs AI")
		return
	if not _guard.is_empty():
		if _guard_fresh:
			_guard_fresh = false
		else:
			_guard = {}                  # saiu e voltou: PVP normal
			_started = false
	if not _started or _state == OVER or _current_player_id() != _player_id:
		_start_battle()
		_wait_start = _guard.is_empty() and not _spectate
	_refresh_ui()

# ---------- dados dos lutadores ----------

## Nome do guardiao da quest: sorteado de forma estavel por (classe, numero do guardiao) + nome da quest. Ex.: "Balthazar - Vulcão 1".
func boss_label(cname: String) -> String:
	var origin := Idle.origin_of(cname)
	var names: Array = BOSS_NAMES.get(origin, BOSS_NAMES["Fire"])
	var g := Idle.guardians_of(cname)
	var nm: String = names[absi((cname + "#" + str(g)).hash()) % names.size()]
	var lvl := int(SaveGame.data["owned"][cname]["level"])
	return "%s - %s" % [nm, Idle.dungeon_name(cname, lvl)]

## Inicia a luta contra o guardiao da quest `cname` (chamado pela tela de quests).
func start_guardian(cname: String) -> void:
	_wait_start = false
	_guard = {"cname": cname, "name": boss_label(cname), "won": false}
	_guard_fresh = true
	_spectate = false
	_enemy_pick = ""
	_fit_key = Vector3.ZERO
	_queue_fit()
	_start_battle()
	_refresh_ui()

const THEMES := {
	"sand": {"name": "Sand", "col": Color("#7d6a48"), "torch": Color("#ffb347")},
	"stone": {"name": "Stone", "col": Color("#5d6472"), "torch": Color("#ffd9a0")},
	"lava": {"name": "Lava", "col": Color("#4a2420"), "torch": Color("#ff6a2a")},
	"ice": {"name": "Ice", "col": Color("#7fa8be"), "torch": Color("#9fe3ff")},
	"sky": {"name": "Clouds", "col": Color("#8a93ab"), "torch": Color("#e8f4ff")},
}
const ELEM_THEME := {"Fire": "lava", "Water": "ice", "Earth": "stone", "Air": "sky"}
const ELEM_PT := {"Fire": "Fire", "Water": "Water", "Earth": "Earth", "Air": "Air"}

## Guardiao especial da fusao: do elemento que o jogador quer somar.
func start_fusion_guardian(cname: String, seq: Array, target: String = "") -> void:
	_wait_start = false
	var elem := str(seq[0]) if not seq.is_empty() else "Fire"
	var names: Array = BOSS_NAMES.get(elem, BOSS_NAMES["Fire"])
	var nm: String = names[absi((cname + "#fusao#" + elem + str(Idle.fusion_tier(cname))).hash()) % names.size()]
	_guard = {"cname": cname, "name": "%s - %s Fusion" % [nm, ELEM_PT.get(elem, elem)], "won": false, "kind": "fusion", "seq": seq, "elem": elem, "target": target}
	_guard_fresh = true
	_spectate = false
	_enemy_pick = ""
	_fit_key = Vector3.ZERO
	_queue_fit()
	_start_battle()
	_refresh_ui()

## Classe do guardiao da fusao: qualquer tier (todos tem o mesmo poder), com a maior fatia do elemento escolhido.
func _fusion_boss_class(pdn: String, elem: String) -> String:
	var best: Array = []
	var best_share := -1.0
	for k in GameData.classes:
		if k == pdn:
			continue
		var comp: Dictionary = GameData.composition(k)
		var tot := 0.0
		for c in comp:
			tot += float(comp[c])
		var share := float(comp.get(elem, 0.0)) / tot if tot > 0.0 else 0.0
		if share > best_share + 0.0005:
			best_share = share
			best = [k]
		elif absf(share - best_share) <= 0.0005:
			best.append(k)
	if best.is_empty():
		return str(GameData.order[0])
	return str(best[randi() % best.size()])

## Super IA com personalidade maxima de combate; g = guardioes ja vencidos naquela quest (fusao conta como 3+).
func _boss_up(b: Dictionary, g: int) -> void:
	# guardioes dos niveis 25, 50 e 75 (g = 0, 1, 2): 50% / 55% / 60% da vida, dano 0.75x / 0.9x / 1.05x
	# e uma IA mais fraca (erra, hesita, escolhe jogadas ruins). Do nivel 100 em diante (e fusoes): vida e dano
	# iguais aos do jogador e IA completa; a dificuldade vem so da IA.
	if g <= 2:
		var hpf: float = [0.5, 0.55, 0.6][g]                # fracao da vida do jogador (v310: mais fraca que antes: 0.65)
		b["taken"] = float(b["taken"]) / hpf                # toma 1/hpf do dano
		b["dealt"] = float(b["dealt"]) * [0.75, 0.9, 1.05][g]   # v310: antes 0.9 / 1.15 / 1.4
		b["ai_aggr"] = [0.6, 0.8, 1.0][g]
		b["ai_dash"] = [0.8, 1.1, 1.4][g]
		b["ai_noise"] = [1.3, 1.1, 0.9][g]
		b["ai_close"] = [5.5, 5.0, 4.4][g]
		b["ai_sloppy"] = [0.7, 0.6, 0.45][g]       # chance de escolher uma das 4 melhores jogadas (nao a melhor)
		b["ai_blunder"] = [0.4, 0.3, 0.2][g]       # chance de jogar uma jogada qualquer
	else:
		b["ai_aggr"] = 1.9 + 0.05 * float(g)
		b["ai_dash"] = 2.6
		b["ai_noise"] = 0.12
		b["ai_close"] = 2.4
	b["boss"] = true

func _make_fighter(cid: String, label: String, pos: Vector2) -> Dictionary:
	var dn := Idle.data_name(cid)
	if not GameData.classes.has(dn):
		dn = "Fire"
	var comp: Dictionary = GameData.composition(dn)
	var total := 0.0
	for k in comp:
		total += float(comp[k])
	var fr := {"Fire": 0.0, "Water": 0.0, "Earth": 0.0, "Air": 0.0}
	if total > 0.0:
		for k in comp:
			if fr.has(k):
				fr[k] = float(comp[k]) / total
	var fire: float = fr["Fire"]
	var water: float = fr["Water"]
	var earth: float = fr["Earth"]
	var air: float = fr["Air"]
	var names := {"Fire": "Fire", "Water": "Water", "Earth": "Earth", "Air": "Air"}
	var parts: Array[String] = []
	for k in ["Fire", "Water", "Earth", "Air"]:
		if float(fr[k]) > 0.0:
			parts.append("%s %d%%" % [names[k], int(round(float(fr[k]) * 100.0))])
	return {
		"label": label, "cname": dn, "cls": GameData.classes[dn], "pos": pos, "hp": HP_MAX,
		"st": {}, "cd": [0, 0, 0, 0], "ult": 0.0, "cols": Idle.class_colors(cid),
		"dealt": 1.0 + FIRE_DEALT * fire + WATER_DEALT * water + EARTH_DEALT * earth,
		"taken": 1.0 + FIRE_TAKEN * fire + EARTH_TAKEN * earth + AIR_TAKEN * air,
		"heal": WATER_HEAL * water * HP_MAX,
		"dash_mult": 1.0 + EARTH_DASH * earth + AIR_DASH * air,
		"brk_power": AIR_BREAK * air,   # defesa que os golpes deste lutador quebram
		"brk": 0.0, "brk_next": 0.0,    # dano extra que ESTE lutador recebe (rodada atual / proxima)
		"elems": " · ".join(parts),
		"fr": fr,
		# personalidade da IA (sorteada a cada luta): todas agressivas, mas cada uma de um jeito
		"ai_aggr": randf_range(1.9, 2.2),     # dificuldade maxima: IA completa, sem erros de proposito
		"ai_dash": randf_range(2.4, 2.8),
		"ai_noise": 0.1,
		"ai_close": randf_range(2.0, 2.8),
		"ai_sloppy": 0.0,                     # nunca escolhe a 2a melhor jogada
		"ai_blunder": 0.0,
		"in": 0.0,                            # dano total recebido (bruto, inclui o que passou da vida)
		"healed": 0.0,                        # cura total recebida (conta como dano negativo)
		"ms": {"uses": [0, 0, 0, 0], "hits": [0, 0, 0, 0], "dmg": [0, 0, 0, 0], "maxhit": 0, "first": 0, "st_taken": 0, "walls": 0, "last": {}, "sx": 0.0, "sy": 0.0, "n": 0},
	}

## Raca do lutador: orc (vida efetiva, durabilidade, resiste a Stun), elfo (dash), anao (esquiva).
func _apply_race(f: Dictionary, rid: String) -> void:
	f["race"] = rid
	if rid == "":
		return
	var hp_b := RaceData.val("hp", rid)
	f["taken"] = float(f["taken"]) * (1.0 - RaceData.val("red", rid)) / (1.0 + hp_b)
	f["stun_res"] = RaceData.val("stun_res", rid)
	f["dodge"] = RaceData.val("dodge", rid)
	f["dash_mult"] = float(f["dash_mult"]) * (1.0 + RaceData.val("dash", rid))

## Bonus da armadura equipada (so o heroi, nunca a IA): dano causado, dano recebido, cura e dash.
func _apply_armor(f: Dictionary, eq_in: Variant = null) -> void:
	var from_other := typeof(eq_in) == TYPE_DICTIONARY
	var eq: Dictionary = (eq_in as Dictionary).duplicate() if from_other else SaveGame.data.get("armor_equip", {}).duplicate()
	f["armor"] = eq                         # visual: pieces show on the hero even without the full set
	var t: Dictionary = ArmorData.totals(eq)    # bonus: only with the 4 pieces of the same set
	f["dealt"] = float(f["dealt"]) * (1.0 + float(t["dmg"]))
	if not from_other and Idle.has_method("blessed") and bool(Idle.call("blessed")):       # bencao da base: aura dourada e +1% de dano
		f["dealt"] = float(f["dealt"]) * 1.01
		f["blessed"] = true
	f["taken"] = float(f["taken"]) * (1.0 - float(t["red"]))
	f["dot_mult"] = 1.0 - float(t["dot"])

## Classe da quest ativa (a que o heroi usa na luta).
func _current_player_id() -> String:
	if not _guard.is_empty():
		return str(_guard["cname"])
	var active: Array = SaveGame.data.get("active", [])
	var pid: String = str(active[0]) if not active.is_empty() else "Fire"
	if not GameData.classes.has(Idle.data_name(pid)):
		pid = "Fire"
	return pid

func _locked() -> bool:
	return _intro_t > 0.0 or _wait_start or _ai_busy

func _start_battle() -> void:
	_battle_tok += 1
	_ai_busy = false
	if _spectate or not _guard.is_empty():
		_wait_start = false
	if GameData.classes.is_empty():
		_f = []
		_started = false
		return
	_roll_arena()
	_fx.clear()
	if _spectate:
		var pool_all: Array = GameData.order.duplicate()
		var ia: String = pool_all[randi() % pool_all.size()]
		var ib: String = pool_all[randi() % pool_all.size()]
		_player_id = ""
		_f = [_make_fighter(ia, "AI 1", _spawns[0]), _make_fighter(ib, "AI 2", _spawns[1])]
		_apply_race(_f[0], RaceData.random_id())
		_apply_race(_f[1], RaceData.random_id())
		_vis = [_f[0]["pos"], _f[1]["pos"]]
		_hp_shown = [HP_MAX, HP_MAX]
		_hp_ghost = [HP_MAX, HP_MAX]
		_win_rain = false
		_intro_t = 0.0
		_round = 1
		_state = PLAN
		_started = true
		_sel = -1
		_planned = false
		_drag = false
		_auto_t = 0.0
		_result_text = ""
		_token_won = false
		_res = {}
		_roll_env()
		_log.clear()
		_log.append("AI 1 (%s) vs AI 2 (%s)." % [_f[0]["cname"], _f[1]["cname"]])
		return
	var active: Array = SaveGame.data.get("active", [])
	var pid: String = active[0] if not active.is_empty() else "Fire"
	if not _guard.is_empty():
		pid = str(_guard["cname"])
	var pdn := Idle.data_name(pid)
	if not GameData.classes.has(pdn):
		pdn = "Fire"
		pid = "Fire"
	var pool: Array = []
	for k in GameData.classes:
		if k != pdn:                      # rival aleatorio de QUALQUER tier
			pool.append(k)
	if pool.is_empty():
		pool = GameData.classes.keys()
	var hopp: Dictionary = _human_opp
	_human_opp = {}
	var ename: String = pool[randi() % pool.size()]
	if _enemy_pick != "" and GameData.classes.has(_enemy_pick) and _guard.is_empty():
		ename = _enemy_pick
	if not hopp.is_empty() and _guard.is_empty():
		ename = str(hopp["cls"])
	if not _guard.is_empty():
		ename = pdn                       # guardiao de quest: sempre da MESMA classe da quest (Water -> Water, Nature -> Nature)
	if str(_guard.get("kind", "")) == "fusion":
		var tdn := Idle.data_name(str(_guard.get("target", "")))
		if tdn != "" and GameData.classes.has(tdn):
			ename = tdn                   # guardiao da fusao: a classe que o jogador quer alcançar
		else:
			ename = _fusion_boss_class(pdn, str(_guard["elem"]))
	_player_id = pid
	if not _guard.is_empty():
		var boss := _make_fighter(ename, str(_guard["name"]), _spawns[1])
		_boss_up(boss, Idle.guardians_of(pid) + 3)
		if ename == pdn:                  # espelho: o guardiao ganha um tom roxo/escuro para nao ficar igual ao heroi
			var bcols: Array = boss["cols"]
			var tinted: Array = []
			for cc in bcols:
				tinted.append((cc as Color).lerp(Color("#8a3cd6"), 0.4).darkened(0.12))
			boss["cols"] = tinted
		_f = [_make_fighter(pid, "You", _spawns[0]), boss]
		_apply_armor(_f[0])
		_apply_race(_f[0], RaceData.current())
		var bfr: Dictionary = boss["fr"]
		var bel := "Fire"
		var bv := -1.0
		for ek in ["Fire", "Water", "Earth", "Air"]:
			if float(bfr[ek]) > bv:
				bv = float(bfr[ek])
				bel = ek
		_set_theme(ELEM_THEME[bel])
	else:
		_f = [_make_fighter(pid, "You", _spawns[0]), _make_fighter(ename, "AI" if hopp.is_empty() else str(hopp["name"]), _spawns[1])]
		_apply_armor(_f[0])
		_apply_race(_f[0], RaceData.current())
		if hopp.is_empty():
			_apply_race(_f[1], RaceData.random_id())
		else:
			if (hopp["cols"] as Array).size() == 3:
				_f[1]["cols"] = hopp["cols"]
			_apply_armor(_f[1], hopp["armor"])
			_apply_race(_f[1], str(hopp["race"]))
			_match_note = "Matched with %s! (beta: their build is controlled by the AI until live sync arrives)" % str(hopp["name"])
		var used_cons: Array = ShopData.consume_for_fight()          # pocao/escudo armados na Loja
		if used_cons.has("boost"):
			_f[0]["dealt"] = float(_f[0]["dealt"]) * 1.10
		if used_cons.has("shield"):
			_f[0]["taken"] = float(_f[0]["taken"]) * 0.95
	_vis = [_f[0]["pos"], _f[1]["pos"]]
	_hp_shown = [HP_MAX, HP_MAX]
	_hp_ghost = [HP_MAX, HP_MAX]
	_win_rain = false
	_intro_t = INTRO_TOTAL if not _guard.is_empty() else 0.0
	_round = 1
	_stall = 0
	_plan_t = PLAN_TIME
	_state = PLAN
	_started = true
	_sel = -1
	_planned = false
	_drag = false
	_result_text = ""
	_token_won = false
	_res = {}
	_roll_env()
	_log.clear()
	if _match_note != "":
		_log.append(_match_note)
		_match_note = ""
	if not _guard.is_empty():
		var prize := "Win to perform the fusion!" if str(_guard.get("kind", "")) == "fusion" else "Win to unlock 25 more levels."
		_log.append("GUARDIAN: %s (%s)! %s" % [_guard["name"], ename, prize])
	else:
		pass
	if _stands != null:
		_stands.queue_redraw()

func _ult_pat(fi: Dictionary) -> Dictionary:
	var want := str(GameData.ultshape.get(str(fi["cname"]), ""))      # formato escolhido em data/ultshape.csv
	for pat in ULT_PATS:
		if str(pat["id"]) == want:
			return pat
	return ULT_PATS[int(str(fi["cname"]).hash() % ULT_PATS.size())]   # sem entrada na tabela: sorteio fixo pelo nome

## Forma da ultimate (formato fixo da classe). A mira define direcao / ponto central.
func _ult_shape(i: int, slot: int, p: Vector2, d: Vector2, rng: float) -> Dictionary:
	var pat := _ult_pat(_f[i])
	var u := str(pat["id"])
	var dir := d.normalized()
	var perp := dir.orthogonal()
	var c := p + dir * minf(d.length(), rng)
	var sh := {"kind": "ult", "a": c, "b": c, "r": 1.0, "type": "ULTIMATE", "slot": slot, "owner": i, "u": u}
	match u:
		"big":
			sh["kind"] = "circle"
			sh["r"] = 4.2
		"blast":
			sh["kind"] = "circle"
			sh["r"] = ULT_R
		"pin":
			sh["kind"] = "circle"
			sh["r"] = 0.9
		"nova":
			sh["kind"] = "circle"
			sh["a"] = p
			sh["b"] = p
			sh["r"] = 2.3
		"ring":
			sh["a"] = p
			sh["b"] = p
			sh["R"] = 3.4
			sh["w"] = 0.65
		"beam":
			sh["a"] = p
			sh["b"] = p + dir * 9.0
			sh["w"] = 0.5
			sh["segs"] = [[p, p + dir * 9.0]]
		"wall":
			sh["w"] = 0.9
			sh["segs"] = [[c - perp * 3.5, c + perp * 3.5]]
		"cross":
			sh["w"] = 0.45
			sh["segs"] = [[c - dir * 3.6, c + dir * 3.6], [c - perp * 3.6, c + perp * 3.6]]
		"cone":
			sh["a"] = p
			sh["b"] = p + dir * 5.5
			sh["dir"] = dir
			sh["len"] = 5.5
			sh["half"] = 0.55
		"volley":
			var cs: Array = []
			for k in 3:
				cs.append(c + Vector2.from_angle(dir.angle() + float(k) * TAU / 3.0) * 1.9)
			sh["cs"] = cs
			sh["r"] = 1.0
	return sh

## Um ponto `p` (com folga `pad`) esta dentro da forma `a`?
func _hit_point(a: Dictionary, p: Vector2, pad: float) -> bool:
	if str(a["kind"]) == "circle":
		var cc: Vector2 = a["a"]
		return p.distance_to(cc) <= float(a["r"]) + pad
	var o: Vector2 = a["a"]
	match str(a.get("u", "")):
		"ring":
			return absf(p.distance_to(o) - float(a["R"])) <= float(a["w"]) + pad
		"cone":
			var v := p - o
			if v.length() < 0.5:
				return true
			if v.length() > float(a["len"]) + pad:
				return false
			return absf(v.angle_to(a["dir"])) <= float(a["half"]) + atan2(pad, v.length())
		"volley":
			for cp in a["cs"]:
				var q: Vector2 = cp
				if p.distance_to(q) <= float(a["r"]) + pad:
					return true
			return false
		"beam", "wall", "cross":
			for sg in a["segs"]:
				var sa: Array = sg
				var cl := Geometry2D.get_closest_point_to_segment(p, sa[0], sa[1])
				if cl.distance_to(p) <= float(a["w"]) + pad:
					return true
			return false
	return false

## Multiplicador de dano pela posicao dentro da area: 1.0 no centro / linha central, EDGE_MIN na borda.
const EDGE_MIN := 0.5
func _edge_mult(a: Dictionary, p: Vector2, pad: float) -> float:
	var t := 0.0
	var k := str(a["kind"])
	if k == "line":
		var cl := Geometry2D.get_closest_point_to_segment(p, a["a"], a["b"])
		t = cl.distance_to(p) / 0.8
	elif k == "circle" and str(a.get("u", "")) != "volley":
		t = p.distance_to(a["a"] as Vector2) / (float(a["r"]) + pad)
	else:
		var o: Vector2 = a["a"]
		match str(a.get("u", "")):
			"ring":
				t = absf(p.distance_to(o) - float(a["R"])) / (float(a["w"]) + pad)
			"cone":
				var v := p - o
				if v.length() >= 0.5:
					t = absf(v.angle_to(a["dir"])) / (float(a["half"]) + atan2(pad, v.length()))
			"volley":
				t = 9.0
				for cp in a["cs"]:
					t = minf(t, p.distance_to(cp as Vector2) / (float(a["r"]) + pad))
			"beam", "wall", "cross":
				t = 9.0
				for sg in a["segs"]:
					var sa: Array = sg
					var cl2 := Geometry2D.get_closest_point_to_segment(p, sa[0], sa[1])
					t = minf(t, cl2.distance_to(p) / (float(a["w"]) + pad))
	return lerpf(1.0, EDGE_MIN, clampf(t, 0.0, 1.0))

## Pontos representativos da forma (para efeitos visuais).
func _ult_points(sh: Dictionary) -> Array:
	var out: Array = []
	var o: Vector2 = sh["a"]
	match str(sh.get("u", "")):
		"ring":
			for k in 6:
				out.append(o + Vector2.from_angle(float(k) * TAU / 6.0) * float(sh["R"]))
		"cone":
			var dv: Vector2 = sh["dir"]
			out.append(o + dv * float(sh["len"]) * 0.5)
			out.append(o + dv * float(sh["len"]))
		"volley":
			for cp in sh["cs"]:
				out.append(cp)
		_:
			for sg in sh.get("segs", []):
				var sa: Array = sg
				out.append(sa[0])
				out.append((sa[0] as Vector2).lerp(sa[1], 0.5))
				out.append(sa[1])
	if out.is_empty():
		out.append(o)
	return out

func _stype(fi: Dictionary, slot: int) -> String:
	var cls: Dictionary = fi["cls"]
	var arr: Array = cls["skill_types"]
	return str(arr[slot])

## Efeitos da skill (ex: ["DASH", "STUN"]); a ultimate e ["ULTIMATE"].
func _sflags(fi: Dictionary, slot: int) -> Array:
	var cls: Dictionary = fi["cls"]
	var arr: Array = cls["skill_flags"]
	return arr[slot]

func _sname(fi: Dictionary, slot: int) -> String:
	var cls: Dictionary = fi["cls"]
	var arr: Array = cls["skill_names"]
	return str(arr[slot])

func _spct(fi: Dictionary, slot: int) -> int:
	var cls: Dictionary = fi["cls"]
	var arr: Array = cls["skill_dmg"]
	return int(arr[slot])

func _srange(fi: Dictionary, slot: int) -> float:
	var cls: Dictionary = fi["cls"]
	var arr: Array = cls.get("ranges", [])
	if slot < arr.size():
		return float(arr[slot])
	return 4.0

## Recarga: so o stun (1 rodada). A ultimate usa carga (ver ULT_NEED), nao recarga.
func _scd(_fi: Dictionary, slot: int) -> int:
	if slot == UNIQ:
		return 2                      # a skill 3 fica 2 rodadas em recarga
	return 1 if slot == 0 else 0      # o stun fica 1 rodada em recarga

func _blocked(fi: Dictionary) -> bool:
	var st: Dictionary = fi["st"]
	for b in BLOCKS:
		if st.has(b):
			return true
	return false

## A classe tem essa habilidade? (a 4a, unica, existe so nas classes de fusao)
func _has_slot(fi: Dictionary, slot: int) -> bool:
	var cls: Dictionary = fi["cls"]
	var arr: Array = cls["skill_names"]
	return slot < arr.size()

## Basicas: 1 linha (stun, dash, ultimate). Fusao: 2 linhas (stun, dash, unica / ultimate).
func _layout_skills() -> void:
	if _f.is_empty() or _skill_btns.size() < NSLOT:
		return
	var four := 1 if _has_slot(_f[0], UNIQ) else 0
	if four == _layout4:
		return
	_layout4 = four
	var order: Array = [0, 1, 3, 2] if four == 1 else [0, 1, 2]     # fusao: 3 skills na linha de cima, ultimate embaixo
	for b in _skill_btns:
		if b.get_parent() != null:
			b.get_parent().remove_child(b)
	for k in order.size():
		var idx := int(order[k])
		var b := _skill_btns[idx]
		(_row_top if (four == 0 or k < 3) else _row_bot).add_child(b)
		b.visible = true
		b.custom_minimum_size = Vector2(0, 58 if four == 1 else 76)
	if four == 0:
		_skill_btns[UNIQ].visible = false
	_row_bot.visible = four == 1

func _can_use(fi: Dictionary, slot: int) -> bool:
	if _blocked(fi):
		return false
	var st: Dictionary = fi["st"]
	var cd: Array = fi["cd"]
	if not _has_slot(fi, slot):
		return false
	if int(cd[slot]) > 0:
		return false
	if slot == 2:
		if _round < ULT_ROUND or float(fi.get("ult", 0.0)) < ULT_NEED:
			return false
		return not st.has("Silence")
	return true

# ---------- interface ----------

func _status_text(fi: Dictionary) -> String:
	var st: Dictionary = fi["st"]
	var parts: Array[String] = []
	for k in st:
		parts.append("%s %d" % [k, int(st[k])])
	if float(fi["brk"]) > 0.0:
		parts.append("Defense broken")
	if bool(fi.get("mom", false)):
		parts.append("Momentum")
	return "  [" + ", ".join(parts) + "]" if not parts.is_empty() else ""

## Fonte do botao de skill: a maior (11..16) em que as duas linhas cabem ao lado do icone.
func _fit_btn(b: Button) -> void:
	var avail := (b.size.x if b.size.x > 60.0 else (size.x - 16.0) / 3.0) - 50.0
	var f := b.get_theme_font("font")
	var sz := 16
	while sz > 13:
		var worst := 0.0
		for ln in b.text.split("\n"):
			worst = maxf(worst, f.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x)
		if worst <= avail:
			break
		sz -= 1
	b.add_theme_font_size_override("font_size", sz)

func _short(fi: Dictionary) -> String:
	return str(fi["label"]).get_slice(" - ", 0)

## "Fire" quando a classe e pura do proprio elemento; senao "Nome (Fire 60% Water 40%)".
func _cls_text(fi: Dictionary) -> String:
	var el := str(fi["elems"])
	var nm := str(fi["cname"])
	if el == "" or el == "%s 100%%" % nm:
		return nm
	return "%s (%s)" % [nm, el]

## Encolhe a fonte do texto ate caber na largura (sem reticencias); se mesmo no minimo nao couber, quebra em 2 linhas.
func _fit_text(lbl: Label, base: int, minsz: int) -> void:
	# uma linha so, altura fixa: encolhe a fonte ate caber e corta o excesso (quebrar linha mudava o tamanho da arena)
	var avail := maxf(80.0, (lbl.size.x if lbl.size.x > 40.0 else size.x) - 6.0)
	var f := lbl.get_theme_font("font")
	var sz := base
	while sz > minsz and f.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > avail:
		sz -= 1
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.autowrap_mode = TextServer.AUTOWRAP_OFF

func _refresh_ui() -> void:
	if _f.is_empty():
		return
	var p: Dictionary = _f[0]
	var e: Dictionary = _f[1]
	_head.text = ("AI vs AI - " if _spectate else "") + "Round %d/%d" % [mini(_round, MAX_ROUNDS), MAX_ROUNDS]
	if not _guard.is_empty():
		_head.text = ("FUSION GUARDIAN • Round" if str(_guard.get("kind", "")) == "fusion" else "GUARDIAN • Round")
		_head.text += " %d/%d" % [mini(_round, MAX_ROUNDS), MAX_ROUNDS]
	if _spectate and _state == PLAN and not _spec_run:
		_head.text = "AI vs AI - match ready: %s vs %s" % [_f[0]["cname"], _f[1]["cname"]]
	_skill_row.visible = not _spectate
	_cont_chk.visible = _spectate
	_spec_btn.visible = _spectate
	_prep.visible = false
	var scr: Array = _score["spec" if _spectate else "pvp"]
	_score_lbl.text = "Score  %s %d  x  %d %s" % [_who(0), int(scr[0]), int(scr[1]), _who(1)]
	if not _spectate:
		# PVP normal: placar vai para a linha do titulo (uma linha a menos = arena maior)
		_head.text += "   %d x %d" % [int(scr[0]), int(scr[1])]
		if _guard.is_empty():
			_head.text += "   Tokens %d" % int(SaveGame.data.get("pvp_tokens", 0))
	_score_row.visible = _spectate
	if _reset_btn != null:
		var rp: Node = _score_row if _spectate else _top_row
		if _reset_btn.get_parent() != rp:
			_reset_btn.get_parent().remove_child(_reset_btn)
			rp.add_child(_reset_btn)
			if rp == _score_row:
				rp.move_child(_reset_btn, 1)
	_pick_row.visible = _admin_ui and not _spectate and _guard.is_empty()
	_lbl_e.text = "%s: %s  %d/%d%s" % [(str(e["label"]) if not _guard.is_empty() else _who(1)), _cls_text(e), int(_hp_shown[1]), int(HP_MAX), _status_text(e)]
	_lbl_p.text = "%s: %s  %d/%d%s" % [_who(0), _cls_text(p), int(_hp_shown[0]), int(HP_MAX), _status_text(p)]
	_nat_e.text = _native_text(e)
	_nat_p.text = _native_text(p)
	_nat_e.visible = _nat_e.text != ""          # sem texto, a linha some e o campo ganha esse espaco
	_nat_p.visible = _nat_p.text != ""
	_queue_fit()
	_lbl_e.visible = false              # nome/HP ja aparecem na arena (nome + barra); sem linha extra
	_lbl_p.visible = false
	for nl in [_nat_e, _nat_p]:         # descricao nativa: 2 linhas fixas em fonte legivel (altura fixa, a arena nao muda)
		(nl as Label).add_theme_font_size_override("font_size", 16)
		(nl as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		(nl as Label).max_lines_visible = 2
	_bar_e.value = _hp_shown[1]
	_bar_p.value = _hp_shown[0]
	var lines: Array[String] = []
	var from := maxi(0, _log.size() - 2)
	for i in range(from, _log.size()):
		lines.append(_log[i])
	_log_lbl.text = "\n".join(lines)
	_layout_skills()
	for i in NSLOT:
		if not _has_slot(p, i):
			continue
		var b := _skill_btns[i]
		var t := _stype(p, i)
		var fl: Array = _sflags(p, i)
		var tags: Array[String] = []
		for fx in fl:
			tags.append(str(TYPE_LABEL.get(fx, fx)))
		var extra := ""
		if fl.has("STATUS") or t == "ULTIMATE":
			var cls: Dictionary = p["cls"]
			var sts: Array = cls["statuses"]
			if not sts.is_empty():
				extra = " • " + str(sts[0])
		var pcd: Array = p["cd"]
		var cd_txt := "no cooldown" if _scd(p, i) == 0 else "CD %d" % _scd(p, i)
		if int(pcd[i]) > 0:
			cd_txt = "cooldown: %d" % int(pcd[i])
		var cd_short := "" if _scd(p, i) == 0 else " · CD %d" % _scd(p, i)
		if int(pcd[i]) > 0:
			cd_short = " · wait %d" % int(pcd[i])
		if i == 2:
			var chg := int(minf(100.0, float(p.get("ult", 0.0))))
			if _round < ULT_ROUND:
				cd_short = " · round %d" % ULT_ROUND
			elif chg >= 100:
				cd_short = " · READY"
			else:
				cd_short = ""                 # a carga aparece na barra do icone
		if i == UNIQ:
			var kit3: Dictionary = (p["cls"] as Dictionary).get("s3", {})
			var wait3 := " · wait %d" % int(pcd[i]) if int(pcd[i]) > 0 else ""
			b.text = "%s\n%s+%s %d%%%s" % [_sname(p, i), str(Skill3.SHAPE_LABEL.get(str(kit3.get("shape", "")), "")), str(Skill3.FX_LABEL.get(str(kit3.get("fx", "")), "")), _spct(p, i), wait3]
		elif i != 2:
			b.text = "%s\n%s %d%%%s" % [_sname(p, i), "+".join(tags), _spct(p, i), cd_short]
		else:
			var upat := _ult_pat(p)
			b.text = "%s\n%s %d%%%s" % [_sname(p, i), str(upat["name"]), int(round(float(_spct(p, i)) * float(upat["mult"]))), cd_short]
		b.disabled = _state != PLAN or _locked() or not _can_use(p, i)
		_skill_ics[i].queue_redraw()
		_fit_btn(b)
		b.set_pressed_no_signal(_sel == i)
		var pc: Array = p["cols"]
		_style_skill_button(b, pc[1], pc[0], pc[2])
	match _state:
		PLAN:
			if _spectate:
				_confirm.text = "Watching..." if _spec_run else "Start match"
				_confirm.disabled = _spec_run
			elif _wait_start:
				_confirm.text = "PVP vs AI"
				_confirm.disabled = false
			elif _blocked(p):
				_confirm.text = "You have no action - pass the round"
				_confirm.disabled = false
			else:
				_confirm.text = "Confirm move" if _planned else "Drag the skill onto the field"
				_confirm.disabled = not _planned or _locked()
		RESOLVE:
			_confirm.text = "Resolving..."
			_confirm.disabled = true
		OVER:
			if _spectate:
				_confirm.text = "Prepare next match"
				_confirm.disabled = false
			else:
				_confirm.text = "New fight vs AI"
				if not _guard.is_empty():
					_confirm.text = "Back to Quests" if bool(_guard["won"]) else "Try again"
				_confirm.disabled = false
	if _btn_player != null:
		_btn_player.visible = not _spectate and _guard.is_empty() and (_wait_start or _state == OVER)
	if _arena != null:
		_arena.queue_redraw()

## Icone do tipo da habilidade + barra de recarga, desenhados por cima do botao.
func _draw_skill_ic(ic: Control, i: int) -> void:
	if SaveGame.off("skillicons"):      # modo texto: nenhum desenho proprio (diagnostico do WebGL no iPhone)
		return
	if _f.is_empty():
		return
	var p: Dictionary = _f[0]
	var sz := ic.size
	var dis := _skill_btns[i].disabled
	var col := Color(1, 1, 1, 0.35 if dis else 0.95)
	var fl: Array = _sflags(p, i)
	var n := maxi(fl.size(), 1)
	var sc := 1.0 if n == 1 else (0.62 if n == 2 else 0.45)
	for idx in fl.size():
		var cy := sz.y * (float(idx) + 0.5) / float(n)
		ic.draw_set_transform(Vector2(22.0, cy), 0.0, Vector2(sc, sc))
		var o := Vector2.ZERO
		match str(fl[idx]):
			"DASH":
				for k in 3:
					var x := -14.0 + float(k) * 7.0
					ic.draw_polyline(PackedVector2Array([Vector2(x, -9), Vector2(x + 7, 0), Vector2(x, 9)]), col, 3.0)
			"STUN":
				ic.draw_polyline(PackedVector2Array([o + Vector2(-3, -14), o + Vector2(6, -3), o + Vector2(-4, 1), o + Vector2(5, 14)]), col, 4.0)
			"STATUS":
				ic.draw_arc(o, 11.0, 0.0, TAU, 20, col, 3.0)
				ic.draw_circle(o, 4.5, col)
			"ULTIMATE":
				var pts := PackedVector2Array()
				for k in 10:
					var rr := 14.0 if k % 2 == 0 else 6.0
					pts.append(o + Vector2.from_angle(-PI / 2.0 + float(k) * PI / 5.0) * rr)
				ic.draw_colored_polygon(pts, col)
	ic.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if i == 2:                       # ultimate: barra de carga
		var chg := clampf(float(p.get("ult", 0.0)) / ULT_NEED, 0.0, 1.0)
		if chg < 1.0 or _round < ULT_ROUND:
			ic.draw_rect(Rect2(0, 0, sz.x, sz.y), Color(0, 0, 0, 0.3))
			ic.draw_rect(Rect2(0, sz.y - 4, sz.x * chg, 4), Color(1.0, 0.8, 0.3, 0.9))
		else:
			ic.draw_rect(Rect2(0, sz.y - 4, sz.x, 4), Color(0.4, 1.0, 0.6, 0.9))
		return
	var cdmax := _scd(p, i)
	var cd := int((p["cd"] as Array)[i])
	if cd > 0 and cdmax > 0:
		var fr := clampf(float(cd) / float(cdmax), 0.0, 1.0)
		ic.draw_rect(Rect2(sz.x * (1.0 - fr), 0, sz.x * fr, sz.y), Color(0, 0, 0, 0.5))
		ic.draw_rect(Rect2(0, sz.y - 4, sz.x * (1.0 - fr), 4), Color(1.0, 0.8, 0.3, 0.9))
	elif not dis:
		ic.draw_rect(Rect2(0, sz.y - 4, sz.x, 4), Color(0.4, 1.0, 0.6, 0.75))

func _style_skill_button(btn: Button, main_c: Color, sec_c: Color, acc_c: Color) -> void:
	var base := main_c.darkened(0.6)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(0)
		sb.set_border_width_all(4 if state == "pressed" or state == "hover_pressed" else 2)
		sb.set_content_margin_all(6)
		sb.content_margin_left = 40.0
		match state:
			"normal":
				sb.bg_color = base
				sb.border_color = main_c.lightened(0.1)
			"hover":
				sb.bg_color = base.lightened(0.1)
				sb.border_color = acc_c
			"pressed", "hover_pressed":
				sb.bg_color = main_c.darkened(0.25)
				sb.border_color = Color.WHITE
			"disabled":
				sb.bg_color = base.darkened(0.35)
				sb.border_color = main_c.darkened(0.55)
		btn.add_theme_stylebox_override(state, sb)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.8))
	btn.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))

## Segurar o botao da habilidade e arrastar ate o campo: o ponto onde soltar vira a mira.
func _on_skill_down(i: int) -> void:
	if _state != PLAN or _locked() or _spectate or _f.is_empty() or not _can_use(_f[0], i):
		return
	_sel = i
	Sfx.play("select")
	_planned = false
	_sdrag = i
	_drag = false
	_refresh_ui()

func _input(ev: InputEvent) -> void:
	if _sdrag < 0:
		return
	if ev is InputEventMouseMotion:
		var lm := _arena.make_input_local(ev) as InputEventMouseMotion
		if Rect2(Vector2.ZERO, _arena.size).has_point(lm.position):
			_aim = _to_units(lm.position)
			_drag = true
		else:
			_drag = false
		_arena.queue_redraw()
	elif ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT or mb.pressed:
			return
		var lb := _arena.make_input_local(ev) as InputEventMouseButton
		if Rect2(Vector2.ZERO, _arena.size).has_point(lb.position):
			_aim = _to_units(lb.position)
			_planned = true               # soltou no campo: mira definida e a jogada sai na hora
			_drag = false
			_sdrag = -1
			_on_confirm()
			_refresh_ui()
			return
		_drag = false
		_sdrag = -1
		_refresh_ui()

func _on_skill_pressed(i: int) -> void:
	if _state != PLAN or _locked() or not _can_use(_f[0], i):
		_refresh_ui()
		return
	_sel = i
	_planned = false
	_refresh_ui()

## Equipamento que o oponente recebe de voce na fila.
func _make_loadout() -> Dictionary:
	var pid := _current_player_id()
	var cols: Array = []
	for c in Idle.class_colors(pid):
		cols.append((c as Color).to_html(false))
	return {"cls": Idle.data_name(pid), "cols": cols, "armor": SaveGame.data.get("armor_equip", {}), "race": RaceData.current()}

func _note_player_btn(t: String) -> void:
	_btn_player.text = t
	_btn_player.disabled = true
	get_tree().create_timer(2.5).timeout.connect(func() -> void:
		if is_instance_valid(_btn_player) and not _q_on:
			_btn_player.text = "PVP vs Player"
			_btn_player.disabled = false)

func _on_vs_player() -> void:
	if _q_on:                                    # segundo toque cancela a busca
		_q_on = false
		SaveGame.online.q_leave()
		_btn_player.text = "PVP vs Player"
		return
	var on = SaveGame.online
	if on == null or not on.enabled() or not on.signed_in():
		_note_player_btn("Sign in with Google to play online")
		return
	_q_on = true
	_q_t = 0.0
	_q_poll = Q_POLL_EVERY
	on.q_join(_make_loadout())
	_btn_player.text = "Searching... tap to cancel"

func _queue_tick(delta: float) -> void:
	if not _q_on:
		return
	_q_t += delta
	_q_poll -= delta
	_btn_player.text = "Searching... %d s (tap to cancel)" % int(_q_t)
	if _q_poll <= 0.0:
		_q_poll = Q_POLL_EVERY
		SaveGame.online.q_poll()
	if _q_t >= Q_TIMEOUT:
		_q_on = false
		SaveGame.online.q_leave()
		_btn_player.text = "PVP vs Player"
		_match_note = "No player found. Fighting the AI instead."
		_start_fight_now()

func _on_queue_state(res: Dictionary) -> void:
	if not _q_on:
		return
	match str(res.get("status", "")):
		"matched":
			_q_on = false
			_btn_player.text = "PVP vs Player"
			var lo: Dictionary = SaveGame.online.clean_loadout(res.get("loadout", {}))
			var cls: String = str(lo.get("cls", ""))
			if lo.is_empty() or not GameData.classes.has(cls):
				_match_note = "Opponent data was invalid. Fighting the AI instead."
				_start_fight_now()
				return
			lo["name"] = str(res.get("name", "Player")).left(20)
			lo["match_id"] = str(res.get("match_id", ""))
			lo["seed"] = int(res.get("seed", 0))
			_human_opp = lo
			_start_fight_now()
		"error", "none", "timeout":
			if str(res.get("status", "")) == "error" and _q_t < Q_TIMEOUT:
				return                           # erro passageiro: o proximo poll tenta de novo
			_q_on = false
			_btn_player.text = "PVP vs Player"
			_start_fight_now()

## Comeca a luta ja (depois da fila): o oponente real, se achado, ou a IA.
func _start_fight_now() -> void:
	_start_battle()
	_wait_start = false
	_plan_t = PLAN_TIME
	_refresh_ui()

func _on_confirm() -> void:
	if _q_on:
		_q_on = false
		SaveGame.online.q_leave()
		_btn_player.text = "PVP vs Player"
	if _wait_start and not _spectate:
		_wait_start = false
		_plan_t = PLAN_TIME
		_refresh_ui()
		return
	if _spectate:
		if _state == OVER:
			_on_prepare()                 # botao "Prepare next match"
		elif _state == PLAN and not _spec_run:
			_spec_run = true              # botao "Start match"
			_plan_t = PLAN_TIME
			_refresh_ui()
		return
	if _state == OVER:
		if not _guard.is_empty() and bool(_guard["won"]):
			_guard = {}
			_started = false
			back_to_quests.emit()         # guardian fights start from the Quests tab: go back there
			return
		_start_battle()
		_refresh_ui()
		return
	if _state != PLAN or _ai_busy:
		return
	var p: Dictionary = _f[0]
	var pp: Dictionary
	if _blocked(p):
		pp = {"slot": -1, "aim": Vector2.ZERO}
	elif _planned and _sel >= 0:
		pp = {"slot": _sel, "aim": _aim}
	else:
		return
	_round_async(pp, false)

## Acabou o tempo: joga a jogada ja mirada (se houver); senao, passa a vez.
func _on_plan_timeout() -> void:
	if _ai_busy:
		return
	var p: Dictionary = _f[0]
	var pp := {"slot": -1, "aim": Vector2.ZERO}
	if not _blocked(p) and _sel >= 0 and (_planned or _drag):
		pp = {"slot": _sel, "aim": _aim}
	elif not _blocked(p):
		_log.append("Time is up: you passed the turn.")
	_round_async(pp, false)

## Linha do tempo da rodada: dashes (um por vez), depois as magias (uma por vez), por fim o dano dos dois juntos.
func _build_seq() -> void:
	_seq.clear()
	var tt := 0.15
	var shapes: Array = _res.get("shapes", [])
	for pass_dash in [true, false]:
		for o in 2:
			for sh in shapes:
				var d: Dictionary = sh
				if int(d["owner"]) != o:
					continue
				var isd := str(d["kind"]) == "dash"
				if isd != pass_dash:
					continue
				var dur := SEG_DASH if isd else SEG_CAST
				_seq.append({"sh": d, "t0": tt, "t1": tt + dur, "dash": isd, "f1": false, "f2": false})
				tt += dur + 0.06
	_t_dmg = tt + 0.1
	_t_end = _t_dmg + DMG_T

## Efeitos de uma magia/dash no momento em que ela acontece (sem dano ainda).
func _spawn_fx_shape(d: Dictionary) -> void:
	var o := int(d["owner"])
	var fi: Dictionary = _f[o]
	var pal: Array = fi["cols"]
	var acc: Color = pal[2]
	var typ := str(d["type"])
	var kind: String = BattleFx.kind_for(fi["cls"], typ, fi["fr"], str(fi["cname"]), int(d.get("slot", -1)))
	var hit := bool(d.get("hit", false))
	match typ:
		"ULTIMATE":
			Sfx.play("cast_ult")
		"STUN":
			Sfx.play("cast_stun")
		"STATUS":
			Sfx.play("cast_status")
		_:
			Sfx.play("cast")
	if not hit:
		Sfx.play("miss", 0.7)
	match str(d["kind"]):
		"circle":
			var big := typ == "ULTIMATE"
			var c: Vector2 = d["a"]
			var r := float(d["r"])
			_fx.add_decal(kind, c, r * (1.0 if big else 0.9), _round)
			_fx.burst(kind, c, r, 1.6 if big else 1.0, acc)
			_fx.shake = maxf(_fx.shake, 7.0 if big else (4.0 if hit else 2.0))
			if big:
				_punch = maxf(_punch, 0.8)
				_zoom_kick(1.0, c, 0.10, 1.6)
		"ult":
			for pt in _ult_points(d):
				var up: Vector2 = pt
				_fx.add_decal(kind, up, 1.2, _round)
				_fx.burst(kind, up, 1.3, 1.4, acc)
			_fx.shake = maxf(_fx.shake, 7.0 if typ == "ULTIMATE" else 3.0)
			_punch = maxf(_punch, 0.8 if typ == "ULTIMATE" else 0.3)
			if typ == "ULTIMATE":
				var uc := Vector2.ZERO
				var un := 0
				for pt2 in _ult_points(d):
					uc += pt2 as Vector2
					un += 1
				_zoom_kick(1.0, uc / float(maxi(un, 1)), 0.10, 1.6)
		"line":
			var e: Vector2 = d["b"]
			_fx.burst(kind, e, 0.6, 0.55, acc)
			_fx.add_decal(kind, e, 0.55, _round)
			_fx.shake = maxf(_fx.shake, 3.0 if hit else 1.0)

## Fim da rodada: o dano dos dois lados aparece junto (faiscas, piscada, pilares quebrando).
func _apply_damage_fx() -> void:
	var ends: Array = _res["e"]
	for sh in _res.get("shapes", []):
		var d: Dictionary = sh
		if bool(d.get("hit", false)):
			var o := int(d["owner"])
			var fi: Dictionary = _f[o]
			var pal: Array = fi["cols"]
			var tgt: Vector2 = ends[1 - o]
			_fx.burst("generic", tgt, 0.5, 0.6, pal[2])
			_fx.flash[1 - o] = 0.25
			_fx.shake = maxf(_fx.shake, 4.0)
			var heavy := str(d["type"]) == "ULTIMATE"
			match str(d["type"]):
				"ULTIMATE":
					Sfx.play("ult_hit")
					Sfx.play("ult_boom", 0.7)
				"STUN":
					Sfx.play("hit_heavy")
				"STATUS":
					Sfx.play("hit_light")
				_:
					Sfx.play("hit_med")
			_hitstop = maxf(_hitstop, 0.15 if heavy else 0.07)
			_punch = maxf(_punch, 1.0 if heavy else 0.45)
			if heavy:
				_zoom_kick(0.8, (_f[0]["pos"] as Vector2).lerp(_f[1]["pos"], 0.5), 0.06, 3.0)
			_ghost_delay = 0.5
	var env_r: Dictionary = _res.get("env", {})
	if str(env_r.get("kind", "")) == "geyser":
		var gp: Vector2 = env_r["pos"]
		_fx.burst("fire", gp, GEYSER_R * 0.8, 2.0, OBS_COL["fire"])
		_fx.ring(gp, 0.3, GEYSER_R, 0.6, Color(1.0, 0.5, 0.15, 0.9), 6.0)
		_fx.shake = maxf(_fx.shake, 6.0)
		for gi in 2:
			if (ends[gi] as Vector2).distance_to(gp) <= GEYSER_R:
				_fx.flash[gi] = 0.3
	if str(env_r.get("kind", "")) == "quake":
		var qc2: Vector2 = env_r["c"]
		var qd2: Vector2 = env_r["d"]
		for qs in 7:
			_fx.burst("quake", qc2 + qd2 * lerpf(-QUAKE_LEN, QUAKE_LEN, float(qs) / 6.0), 0.5, 0.8, OBS_COL["earth"])
		_fx.shake = maxf(_fx.shake, 8.0)
		for qgi in 2:
			if _in_quake(ends[qgi] as Vector2):
				_fx.flash[qgi] = 0.3
		for qsv in env_r.get("stones", []):
			var sv: Vector3 = qsv
			if _obs.size() >= OBS_CAP:
				break
			_obs.append(sv)
			_obs_hp.append(OBS_HP)
			_obs_off.append(Vector2.ZERO)
			_obs_el.append("earth")
			_obs_grp.append(-1)
			_fx.burst("quake", Vector2(sv.x, sv.y), 0.8, 1.2, Color("#c9b28a"))
	var evs: Array = _res.get("obs", [])
	var rem: Array = []
	for ev in evs:
		var e: Dictionary = ev
		var k := int(e["k"])
		var pfrom: Vector2 = e.get("from", e["pos"])
		var pto: Vector2 = e["pos"]
		if pfrom.distance_to(pto) > 0.05:              # trilha de poeira do deslize
			for tk in 4:
				_fx.burst("quake", pfrom.lerp(pto, float(tk) / 3.0), 0.35, 0.4, Color("#c9b28a"))
		if str(e.get("hit", "")) != "":
			_fx.burst("quake", pto, 0.7, 0.9, Color("#c9b28a"))
			_fx.shake = maxf(_fx.shake, 6.0)
		if bool(e["boom"]):
			rem.append(k)
			var p: Vector2 = e["pos"]
			var el: String = e.get("el", "fire")
			var ec: Color = OBS_COL[el]
			var fk := {"fire": "fire", "water": "ice", "earth": "quake", "air": "wind"}[el] as String
			_fx.burst(fk, p, BOOM_R * 0.7, 2.2, ec)
			_fx.burst("quake", p, BOOM_R * 0.5, 1.0, Color("#c9b28a"))
			_fx.ring(p, 0.3, BOOM_R, 0.6, Color(ec.r, ec.g, ec.b, 0.9), 6.0)
			_fx.add_decal(fk, p, 1.3, _round)
			_fx.shake = maxf(_fx.shake, 11.0)
			Sfx.play("boom")
			Sfx.play("boom_glass", 0.7)
			_hitstop = maxf(_hitstop, 0.18)
			_punch = 1.0
			_zoom_kick(1.0, p, 0.09, 2.0)
			_ghost_delay = 0.5
			for i in 2:
				if (ends[i] as Vector2).distance_to(p) <= BOOM_R:
					_fx.flash[i] = 0.3
		elif k < _obs_hp.size():
			_obs_hp[k] = float(e["hp"])
			var po: Vector3 = _obs[k]
			_obs[k] = Vector3(pto.x, pto.y, po.z)
			if k < _obs_off.size():
				_obs_off[k] = pfrom - pto               # o desenho desliza do ponto antigo ate o novo
			var p2: Vector2 = e["pos"]
			_fx.burst("quake", p2, 0.5, 0.5, OBS_COL[e.get("el", "earth")])
			Sfx.play("pillar_hit")
	var max_amt := 0.0
	for fl0 in _res.get("floaters", []):
		var ft0 := str((fl0 as Dictionary).get("text", ""))
		if ft0.begins_with("-"):
			max_amt = maxf(max_amt, absf(float(ft0.to_int())))
	if max_amt > 0.0:                      # quanto maior o golpe, mais a tela treme, pausa e da soco de zoom
		_fx.shake = maxf(_fx.shake, 3.0 + minf(max_amt / 28.0, 12.0))
		_hitstop = maxf(_hitstop, 0.05 + minf(max_amt / 2400.0, 0.2))
		_punch = maxf(_punch, minf(max_amt / 380.0, 1.0))
		if max_amt >= 140.0:
			var lo := 0 if float(_f[0]["hp"]) < float(_f[1]["hp"]) else 1
			_zoom_kick(minf(max_amt / 300.0, 1.0), (_res["e"][lo] as Vector2), 0.05 + minf(max_amt / 4000.0, 0.04), 3.0)
	for ko_i in 2:
		if float(_f[ko_i]["hp"]) <= 0.0:      # nocaute: pausa longa, flash e tremor forte
			_hitstop = maxf(_hitstop, 0.55)
			_punch = 1.0
			_zoom_kick(1.0, (_res["e"][ko_i] as Vector2), 0.17, 0.9)
			_fx.shake = maxf(_fx.shake, 15.0)
			_fx.flash[ko_i] = 0.6
			_fx.burst("generic", _res["e"][ko_i], 1.4, 2.4, Color("#ffffff"))
	for fl in _res.get("floaters", []):
		var fld: Dictionary = fl
		var ftxt := str(fld.get("text", ""))
		if ftxt.begins_with("+"):
			Sfx.play("heal")
		elif (fld.get("col", Color.WHITE) as Color).is_equal_approx(Color("#ff9f43")):
			Sfx.play("dot")
	rem.sort()
	rem.reverse()
	for k in rem:
		if k < _obs.size():
			_obs.remove_at(k)
			_obs_hp.remove_at(k)
			_obs_el.remove_at(k)
			if k < _obs_grp.size():
				_obs_grp.remove_at(k)
			if k < _obs_off.size():
				_obs_off.remove_at(k)

func _begin_round(plans: Array) -> void:
	if not _spectate:
		Sfx.play("confirm")
	_resolve(plans)
	_sel = -1
	_planned = false
	_state = RESOLVE
	_t = 0.0
	_impact_done = false
	_fx_dash_done = false
	_build_seq()
	_refresh_ui()

# ---------- mouse ----------

## ---------- arena aleatoria ----------

func _shape_poly(kind: String) -> PackedVector2Array:
	match kind:
		"square":
			return PackedVector2Array([Vector2(0.2, 0.2), Vector2(9.8, 0.2), Vector2(9.8, 9.8), Vector2(0.2, 9.8)])
		"diamond":
			return PackedVector2Array([Vector2(5, 0.1), Vector2(9.9, 5), Vector2(5, 9.9), Vector2(0.1, 5)])
		"triangle":
			return PackedVector2Array([Vector2(5, 0.2), Vector2(9.7, 8.8), Vector2(0.3, 8.8)])
		"triangle_down":
			return PackedVector2Array([Vector2(0.3, 1.2), Vector2(9.7, 1.2), Vector2(5, 9.8)])
		"hexagon":
			return _ngon(6, 5.0, 0.0)
		"octagon":
			return _ngon(8, 5.0 / cos(PI / 8.0), PI / 8.0)
		"pentagon":
			return _ngon(5, 5.0, -PI * 0.5)
		"rect":
			return PackedVector2Array([Vector2(1.2, 0.2), Vector2(8.8, 0.2), Vector2(8.8, 9.8), Vector2(1.2, 9.8)])
	return PackedVector2Array()   # circulo

func _ngon(n: int, r: float, rot: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in n:
		pts.append(Vector2(5, 5) + Vector2.from_angle(rot + TAU * float(k) / float(n)) * r)
	return pts

func _edge_margin(p: Vector2) -> float:
	## distancia do ponto ate a borda da arena (negativa se estiver fora)
	if _poly.is_empty():
		return 5.0 - p.distance_to(Vector2(5, 5))
	var best := 1e9
	for k in _poly.size():
		var q := Geometry2D.get_closest_point_to_segment(p, _poly[k], _poly[(k + 1) % _poly.size()])
		best = minf(best, p.distance_to(q))
	return best if Geometry2D.is_point_in_polygon(p, _poly) else -best

## Elemento do cenario: lava = fogo, gelo = agua, pedra/areia = terra, ceu = ar.
func _env() -> String:
	match _theme:
		"lava":
			return "fire"
		"ice":
			return "water"
		"sky":
			return "air"
	return "earth"

func _set_theme(th: String) -> void:
	_theme = th
	_obs_hp_max = OBS_HP
	for k in _obs_hp.size():
		_obs_hp[k] = _obs_hp_max

func _dash_env() -> float:
	return ICE_DASH if _env() == "water" else 1.0

## Terra: o ponto esta dentro da faixa fina de areia lenta (ela atravessa a arena de lado a lado)?
func _in_sand(p: Vector2) -> bool:
	if _env() != "earth" or _sand_d == Vector2.ZERO:
		return false
	return absf((p - _sand_c).cross(_sand_d)) <= SAND_HALF

## Multiplicador de dash para quem comeca a rodada em `p` (gelo alonga, areia lenta encurta).
func _dash_at(p: Vector2) -> float:
	return _dash_env() * (SAND_DASH if _in_sand(p) else 1.0)

## Efeito especial do cenario para a proxima rodada: erupcao de lava marcada no chao ou vento.
func _roll_env() -> void:
	_geyser = Vector2.INF
	_wind = Vector2.ZERO
	_sand_d = Vector2.ZERO
	_quake_c = Vector2.INF
	if _env() == "earth":
		# arena instavel: um muro de tremor marcado no chao; no fim da rodada pedras sobem dele e viram obstaculos
		for tries in 30:
			var qd := Vector2.from_angle(randf() * TAU)
			var qc := Vector2(5, 5) + Vector2.from_angle(randf() * TAU) * randf_range(0.0, 2.8)
			if _edge_margin(qc + qd * QUAKE_LEN) < 0.6 or _edge_margin(qc - qd * QUAKE_LEN) < 0.6:
				continue
			_quake_c = qc
			_quake_d = qd
			break
	if _env() == "fire":
		for tries in 30:
			var q := Vector2(5, 5) + Vector2.from_angle(randf() * TAU) * randf_range(0.4, 3.4)
			if _edge_margin(q) < GEYSER_R * 0.7:
				continue
			var ok := true
			for fi in _f:
				if (fi["pos"] as Vector2).distance_to(q) < GEYSER_R + 0.3:
					ok = false
			if ok:
				_geyser = q
				break
	elif _env() == "air":
		_wind = Vector2.from_angle(randf() * TAU) * WIND_DIST

## Terra: o ponto esta em cima do muro de tremor desta rodada?
func _in_quake(pt: Vector2) -> bool:
	if _quake_c == Vector2.INF or _env() != "earth":
		return false
	var rel := pt - _quake_c
	return absf(rel.dot(_quake_d)) <= QUAKE_LEN + 0.1 and absf(rel.cross(_quake_d)) <= QUAKE_HALF + HERO_R * 0.5

## Terra: lugar livre para uma pedra subir (dentro da arena, sem pilar/furo perto e longe dos lutadores).
func _stone_ok(pt: Vector2, r: float, fighters: Array, extra: Array) -> bool:
	if _edge_margin(pt) < r + 0.5:
		return false
	for fp in fighters:
		if pt.distance_to(fp as Vector2) < r + HERO_R + 0.6:
			return false
	for o in _obs + _pits + extra:
		var ov: Vector3 = o
		if pt.distance_to(Vector2(ov.x, ov.y)) < r + ov.z + 0.6:
			return false
	return true

## Valor (para `me`) do efeito do cenario: a IA foge da erupcao e tenta empurrar o inimigo para ela.
func _env_score(ends: Array, me: int) -> float:
	var sc := 0.0
	if _env() == "fire" and _geyser != Vector2.INF:
		if (ends[me] as Vector2).distance_to(_geyser) <= GEYSER_R + 0.15:
			sc -= GEYSER_DMG * 1.3
		if (ends[1 - me] as Vector2).distance_to(_geyser) <= GEYSER_R + 0.15:
			sc += GEYSER_DMG * 0.9
	if _env() == "earth" and _quake_c != Vector2.INF:
		if _in_quake(ends[me] as Vector2):
			sc -= QUAKE_DMG * 1.3
		if _in_quake(ends[1 - me] as Vector2):
			sc += QUAKE_DMG * 0.9
	return sc

func _roll_arena() -> void:
	var kinds := ["square"]                  # arena sempre quadrada: aproveita todos os cantos
	var names := {"circle": "Round", "square": "Square", "diamond": "Diamond", "triangle": "Triangular", "triangle_down": "Triangular", "hexagon": "Hexagonal", "octagon": "Octagonal", "pentagon": "Pentagonal", "rect": "Rectangular"}
	var kind: String = kinds[randi() % kinds.size()]
	_poly = _shape_poly(kind)
	_obs = []
	_obs_hp = []
	_obs_el = []
	_obs_grp = []
	_walls = {}
	_obs_off = []
	_pits = []
	_zones = []
	# posicoes iniciais: eixo vertical, ajustadas para dentro da arena
	_spawns = [_in_arena(Vector2(5.0, 8.4), 0.9), _in_arena(Vector2(5.0, 1.6), 0.9)]
	var layout := randi() % 10          # 0, 8 e 9: arena vazia (mais chao para lutar)
	var tags: Array = []
	var c := Vector2(5, 5)
	if layout >= 5 and layout <= 7:       # furo no meio
		var pr := randf_range(1.0, 1.7) * OBS_SCALE
		_pits.append(Vector3(5.0, 5.0, pr))
		tags.append("center pit")
	match layout:
		0:
			pass
		1, 5:                             # 4 pilares em x
			for sx in [-2.6, 2.6]:
				for sy in [-1.7, 1.7]:
					_try_pillar(c + Vector2(sx, sy), 0.55)
			tags.append("4 pillars")
		2:                                # 2 pilares laterais
			for sx in [-3.0, 3.0]:
				_try_pillar(c + Vector2(sx, 0.0), 0.7)
			tags.append("2 pillars")
		3, 6:                             # anel de pilares
			var n := 6 if layout == 3 else 4
			var rr := 3.2
			var ph := randf() * TAU
			for k in n:
				_try_pillar(c + Vector2.from_angle(ph + TAU * float(k) / float(n)) * rr, 0.5)
			tags.append("%d pillars" % n)
		4, 7:                             # pares aleatorios (simetria central)
			var pairs := randi_range(1, 3)
			for k in pairs:
				var rr2 := randf_range(2.0, 3.6)
				var an := randf() * TAU
				var pr2 := randf_range(0.4, 0.8)
				var p := c + Vector2.from_angle(an) * rr2
				_try_pillar(p, pr2)
				_try_pillar(c * 2.0 - p, pr2)
			tags.append("random obstacles")
	if _obs.is_empty() and _pits.is_empty():
		tags.append("no obstacles")
	var th_roll: String = ["lava", "ice", "stone", "sky"][randi() % 4]
	if th_roll == "stone" and randf() < 0.5:
		th_roll = "sand"
	_set_theme(th_roll)
	_arena_name = "%s • %s • %s" % [str(names[kind]), THEMES[_theme]["name"], ", ".join(tags)]
	_fit_key = Vector3.ZERO
	if _stands != null:
		_stands.queue_redraw()
	if _arena != null:
		_arena.queue_redraw()

func _try_pillar(p: Vector2, r_in: float) -> void:
	var r := r_in * OBS_SCALE
	if _edge_margin(p) < r + 0.9:
		return
	for sp in _spawns:
		if p.distance_to(sp) < r + 1.6:
			return
	for o in _obs + _pits:
		var ov: Vector3 = o
		if p.distance_to(Vector2(ov.x, ov.y)) < r + ov.z + 0.7:
			return
	_obs.append(Vector3(p.x, p.y, r))
	_obs_hp.append(OBS_HP)
	_obs_off.append(Vector2.ZERO)
	_obs_el.append(OBS_ELS[randi() % OBS_ELS.size()])
	_obs_grp.append(-1)

## Paredes de elemento: fileira de blocos (cada bloco e um obstaculo de verdade), alinhados e com bisel.
func _draw_walls(a: CanvasItem) -> void:
	for gid in _walls.keys():
		var grow: float = clampf((_fx.clock - float(_walls[gid]["t0"])) / 0.35, 0.0, 1.0)
		grow = 1.0 - pow(1.0 - grow, 3.0)
		for oi in _obs.size():
			if oi >= _obs_grp.size() or int(_obs_grp[oi]) != int(gid):
				continue
			var ov: Vector3 = _obs[oi]
			var off: Vector2 = _obs_off[oi] if oi < _obs_off.size() else Vector2.ZERO
			var c := _pp(Vector2(ov.x, ov.y) + off)
			var el: String = _obs_el[oi]
			var col: Color = OBS_COL[el]
			# cada bloco da parede e uma coluna redonda vista de cima (pilar de terra, fogo, agua ou ar)
			var rr: float = ov.z * _px * 0.98 * (0.35 + 0.65 * grow)
			var clk: float = _fx.clock
			var ph: float = float(oi) * 1.7
			var sd: int = oi * 37 + 11
			a.draw_colored_polygon(_rock_poly(c + Vector2(3, 5), rr * 0.95, 9, sd, 0.15, 0.0), Color(0, 0, 0, 0.32))
			match el:
				"fire":
					# labareda vista de cima: petalas de chama em camadas, de fora (vermelho) para dentro (amarelo)
					a.draw_circle(c, rr * 1.6, Color(1.0, 0.4, 0.08, 0.10 + 0.05 * sin(clk * 6.0 + ph)))
					a.draw_colored_polygon(_rock_poly(c, rr * 0.8, 9, sd, 0.2, 0.0), Color(0.12, 0.04, 0.02))
					for ly in 3:
						var lc: Color = [Color(0.85, 0.16, 0.05, 0.95), Color(1.0, 0.5, 0.1, 0.95), Color(1.0, 0.86, 0.3, 0.97)][ly]
						var lk: float = [1.0, 0.72, 0.45][ly]
						var np: int = 7 - ly
						for fk in np:
							var fa: float = ph + float(fk) * TAU / float(np) + float(ly) * 0.35 + 0.35 * sin(clk * 2.0 + float(fk + ly))
							var fl: float = rr * lk * (1.05 + 0.35 * sin(clk * (8.0 + float(ly)) + float(fk * 3 + ly) + ph))
							var fd := Vector2.from_angle(fa)
							var ft := fd.orthogonal()
							var fw: float = rr * 0.30 * lk
							a.draw_colored_polygon(PackedVector2Array([c - fd * rr * 0.1 - ft * fw, c + fd * fl * 0.55 - ft * fw * 1.15, c + fd * fl + ft * sin(clk * 12.0 + float(fk)) * fw * 0.3, c + fd * fl * 0.55 + ft * fw * 1.15, c - fd * rr * 0.1 + ft * fw]), lc)
					a.draw_circle(c, rr * (0.2 + 0.05 * sin(clk * 11.0 + ph)), Color(1.0, 1.0, 0.85))
					for ek in 3:
						var ep: float = fposmod(clk * 0.9 + float(ek) * 0.33 + ph, 1.0)
						a.draw_circle(c + Vector2.from_angle(ph + float(ek) * 2.1) * rr * (0.3 + ep * 0.9), maxf(1.2, rr * 0.06), Color(1.0, 0.8, 0.3, 1.0 - ep))
				"water":
					# estacas de gelo: cristal central facetado + lascas pontudas em volta
					a.draw_circle(c, rr * 1.25, Color(0.6, 0.9, 1.0, 0.10))
					for kk in 6:
						var ka: float = ph * 0.3 + float(kk) * TAU / 6.0 + 0.3 * _hash01(sd + kk)
						var kl: float = rr * (0.95 + 0.3 * _hash01(sd * 3 + kk))
						var kd := Vector2.from_angle(ka)
						var kt := kd.orthogonal()
						var kw: float = rr * 0.26
						var tip := c + kd * kl
						var mid := c + kd * kl * 0.42
						a.draw_colored_polygon(PackedVector2Array([c, mid - kt * kw, tip]), Color(0.45, 0.78, 0.98))
						a.draw_colored_polygon(PackedVector2Array([c, mid + kt * kw, tip]), Color(0.85, 0.97, 1.0))
						a.draw_polyline(PackedVector2Array([mid - kt * kw, tip, mid + kt * kw]), Color(0.1, 0.35, 0.6, 0.9), 1.5)
					var hexc := PackedVector2Array()
					for hk in 6:
						hexc.append(c + Vector2.from_angle(ph * 0.3 + float(hk) * TAU / 6.0) * rr * 0.42)
					a.draw_colored_polygon(hexc, Color(0.7, 0.92, 1.0))
					for hk in 6:
						a.draw_colored_polygon(PackedVector2Array([c, hexc[hk], hexc[(hk + 1) % 6]]), Color(1, 1, 1, 0.55) if hk % 2 == 0 else Color(0.5, 0.8, 1.0, 0.6))
					hexc.append(hexc[0])
					a.draw_polyline(hexc, Color(0.1, 0.35, 0.6, 0.9), 1.5)
					var gl: float = fposmod(clk * 0.7 + ph, 1.0)
					a.draw_circle(c + Vector2.from_angle(ph) * rr * 0.6 * gl, maxf(1.5, rr * 0.07), Color(1, 1, 1, sin(gl * PI)))
				"air":
					# pilar de ar visto de cima: nucleo claro e bracos de vento em espiral girando
					a.draw_circle(c, rr * 1.3, Color(0.8, 0.95, 1.0, 0.10))
					a.draw_circle(c, rr, Color(0.82, 0.94, 0.98, 0.30))
					for arm in 3:
						var pts := PackedVector2Array()
						var a0: float = clk * 3.0 + ph + float(arm) * TAU / 3.0
						for sk in 14:
							var tt: float = float(sk) / 13.0
							pts.append(c + Vector2.from_angle(a0 + tt * 2.6) * rr * (0.12 + 0.92 * tt))
						a.draw_polyline(pts, Color(1, 1, 1, 0.9), 3.0)
						a.draw_polyline(pts, Color(0.7, 0.9, 1.0, 0.4), 6.0)
					a.draw_circle(c, rr * 0.14, Color(1, 1, 1, 0.95))
					for dk in 4:
						var da: float = -clk * 2.6 + ph + float(dk) * TAU / 4.0
						a.draw_circle(c + Vector2.from_angle(da) * rr * 1.08, maxf(1.5, rr * 0.07), Color(1, 1, 1, 0.8))
				_:
					# pedacos de pedra: rocha facetada principal + duas pedras menores coladas
					for pk in 2:
						var pa: float = ph + 1.3 + float(pk) * 3.1
						var pc2 := c + Vector2.from_angle(pa) * rr * 0.78
						a.draw_colored_polygon(_rock_poly(pc2, rr * 0.38, 6, sd + 5 + pk, 0.3, pa), col.darkened(0.35))
						a.draw_colored_polygon(_rock_poly(pc2 + Vector2(-1, -2), rr * 0.26, 6, sd + 5 + pk, 0.3, pa), col.lightened(0.05))
					var rk := _rock_poly(c, rr, 9, sd, 0.22, 0.0)
					a.draw_colored_polygon(rk, col.darkened(0.45))
					var rc := c + Vector2(-rr * 0.12, -rr * 0.14)
					for fk in rk.size():
						var q1: Vector2 = c + (rk[fk] - c) * 0.9
						var q2: Vector2 = c + (rk[(fk + 1) % rk.size()] - c) * 0.9
						var shade: float = 0.28 - 0.5 * float(fk) / float(rk.size())
						a.draw_colored_polygon(PackedVector2Array([rc, q1, q2]), col.lightened(shade) if shade > 0.0 else col.darkened(-shade))
					var rko := PackedVector2Array(rk)
					rko.append(rk[0])
					a.draw_polyline(rko, Color(0.06, 0.04, 0.08, 0.95), 2.0)
					a.draw_line(c + Vector2(-rr * 0.1, -rr * 0.5), c + Vector2(rr * 0.15, rr * 0.1), col.darkened(0.7), 2.0)

## Poligono irregular (pedra/cristal): n vertices com raio variando de forma estavel pela semente.
func _rock_poly(c: Vector2, r: float, n: int, seed_i: int, jit: float, rot: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in n:
		var rr2: float = r * (1.0 - jit + 2.0 * jit * _hash01(seed_i * 13 + k * 7 + 3))
		out.append(c + Vector2.from_angle(rot + float(k) * TAU / float(n)) * rr2)
	return out

## Mantem um ponto dentro da arena (circulo ou poligono convexo), a `pad` da borda.
func _in_arena(v: Vector2, pad: float) -> Vector2:
	if _poly.is_empty():
		var c := Vector2(ARENA, ARENA) * 0.5
		var d := v - c
		var lim := ARENA * 0.5 - pad
		if d.length() > lim:
			return c + d.normalized() * lim
		return v
	var cur := v
	for _it in 3:
		var inside := Geometry2D.is_point_in_polygon(cur, _poly)
		var best_q := Vector2.ZERO
		var best_d := 1e9
		for k in _poly.size():
			var q := Geometry2D.get_closest_point_to_segment(cur, _poly[k], _poly[(k + 1) % _poly.size()])
			var dd := cur.distance_to(q)
			if dd < best_d:
				best_d = dd
				best_q = q
		if inside and best_d >= pad - 0.001:
			break
		var inward: Vector2
		if inside:
			inward = (cur - best_q).normalized() if best_d > 0.0001 else (Vector2(5, 5) - best_q).normalized()
		else:
			inward = (best_q - cur).normalized() if best_d > 0.0001 else (Vector2(5, 5) - best_q).normalized()
		cur = best_q + inward * pad
	return cur

func _to_units(local: Vector2) -> Vector2:
	return _in_arena((local - _off) / _px, 0.0)

func _on_arena_input(ev: InputEvent) -> void:
	if _state != PLAN or _sel < 0 or _locked():
		return
	if ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_drag = true
			_aim = _to_units(mb.position)
			_planned = false
		elif _drag:
			_drag = false
			_aim = _to_units(mb.position)
			_planned = true
			_refresh_ui()
		_arena.queue_redraw()
	elif ev is InputEventMouseMotion and _drag:
		var mm: InputEventMouseMotion = ev
		_aim = _to_units(mm.position)
		_arena.queue_redraw()

# ---------- IA ----------

## IA agressiva: para cada jogada possivel (habilidade + mira) simula contra varias jogadas provaveis do
## jogador e escolhe a de melhor saldo (dano causado + efeitos - dano recebido). Nao ve a jogada real.
func _est_dmg(i: int, slot: int) -> float:
	return _final_dmg(i, slot)

## Dano de uma habilidade com todos os modificadores (passivos, status, defesa quebrada).
func _final_dmg(i: int, slot: int) -> float:
	var fi: Dictionary = _f[i]
	var fo: Dictionary = _f[1 - i]
	var d := ATK * float(_spct(fi, slot)) / 100.0
	if _stype(fi, slot) == "ULTIMATE":
		d *= float(_ult_pat(fi)["mult"])         # formato dificil de acertar = mais dano
	var st_i: Dictionary = fi["st"]
	var st_o: Dictionary = fo["st"]
	if st_i.has("Weakness"):
		d *= 0.7
	if st_o.has("Vulnerability"):
		d *= 1.3
	d *= float(fi["dealt"]) * float(fo["taken"]) * (1.0 + float(fo["brk"]))
	if bool(fi.get("mom", false)) and _stype(fi, slot) != "DASH":
		d *= 1.0 + MOMENTUM                  # impulso: o golpe depois de um dash bate mais forte
	if slot == UNIQ and _s3_fx(fi) == "execute" and float(fo["hp"]) < HP_MAX * 0.4:
		d *= 1.6                             # skill 3 "execute": mais forte contra rival com pouca vida
	if st_o.has("Shield"):
		d *= 0.6
	if i == 1:
		d *= AI_DMG_MULT
	return d

func _effect_bonus(i: int, slot: int) -> float:
	var fi: Dictionary = _f[i]
	var t := _stype(fi, slot)
	var fl: Array = _sflags(fi, slot)
	var b := 0.0
	if fl.has("STUN"):
		b += 45.0
	if fl.has("STATUS") or t == "ULTIMATE":
		var cls: Dictionary = fi["cls"]
		var sts: Array = cls["statuses"]
		for sname in sts:
			if DOTS.has(sname):
				b += 35.0
			elif BLOCKS.has(sname):
				b += 60.0
			else:
				b += 20.0
	if slot == UNIQ:
		b += float({"pull": 25, "push": 20, "zone": 35, "clone": 35, "invis": 30, "wall_el": 20, "swap": 15, "blink": 20, "leech": 30,
			"shield": 30, "execute": 25, "reflect": 25, "drain": 25, "cleanse": 15, "haste": 20, "aura": 35}.get(_s3_fx(fi), 0))
	return b

## Fracao de 8 direcoes por onde `p` ainda consegue sair (a ~1.9 de distancia): arena, pilares, furos e blocos extras.
## Perto de 0 = encurralado (canto, entre paredes, com o corpo do rival na frente).
func _open_frac(p: Vector2, extra: Array) -> float:
	var open := 0
	for k in 8:
		var dv := Vector2.from_angle(float(k) * TAU / 8.0)
		var q := p + dv * 1.9
		var q2 := p + dv * 0.95
		var ok := _edge_margin(q) >= HERO_R + 0.25
		if ok:
			for lst in [_obs, _pits, extra]:
				for ob in lst:
					var ov: Vector3 = ob
					var oc := Vector2(ov.x, ov.y)
					if q.distance_to(oc) < ov.z + HERO_R or q2.distance_to(oc) < ov.z + HERO_R:
						ok = false
						break
				if not ok:
					break
		if ok:
			open += 1
	return float(open) / 8.0

## Blocos que a skill 3 (parede de elemento ou forma Wall) faria nascer, sem criar nada (usado pela IA para planejar).
func _wall_blocks_for(i: int, act: Dictionary, s_pos: Array) -> Array:
	var out: Array = []
	if act.is_empty() or int(act.get("slot", -1)) != UNIQ:
		return out
	var fx := _s3_fx(_f[i])
	var u := str(act.get("u", "circle"))
	var center: Vector2 = act["b"] if (u == "beam" or u == "cone") else act["a"]
	var perp := Vector2.ZERO
	var length := 3.6
	var wr := 0.5
	if fx == "wall_el":
		var dw: Vector2 = center - (s_pos[i] as Vector2)
		if dw.length() < 0.1:
			dw = (s_pos[1 - i] as Vector2) - (s_pos[i] as Vector2)
		perp = dw.normalized().orthogonal()
	elif u == "wall":
		var sgs: Array = act.get("segs", [])
		if sgs.is_empty():
			return out
		var sg: Array = sgs[0]
		var wdv: Vector2 = (sg[1] as Vector2) - (sg[0] as Vector2)
		perp = wdv.normalized()
		length = minf(wdv.length(), 5.6)
		wr = 0.55
	else:
		return out
	var n := clampi(int(round(length / (wr * 2.0))), 2, 7)
	var step := length / float(n)
	for k in n:
		var wp: Vector2 = center + perp * (float(k) - float(n - 1) * 0.5) * step
		if _edge_margin(wp) < wr + 0.15:
			continue
		var okp := true
		for ob in _obs + _pits:
			var ov: Vector3 = ob
			if wp.distance_to(Vector2(ov.x, ov.y)) < wr + ov.z - 0.1:
				okp = false
		if okp:
			out.append(Vector3(wp.x, wp.y, wr))
	return out

func _ai_aims(me: int, slot: int) -> Array:
	var e: Dictionary = _f[me]
	var pp: Vector2 = _f[1 - me]["pos"]
	var ep: Vector2 = e["pos"]
	var rng := _srange(e, slot)
	var aims: Array = [pp, ep]
	var toward := (pp - ep).normalized()
	var side := toward.orthogonal()
	for k in [-3.0, -1.5, 1.5, 3.0]:
		aims.append(pp + side * k)
	aims.append(pp - toward * 2.0)
	aims.append(pp + toward * 2.0)
	for ang in 8:
		aims.append(ep + Vector2.from_angle(float(ang) * TAU / 8.0) * rng)
	# pilares: acertar um pilar perto do inimigo (ou empurrar a explosao para ele) pode virar uma armadilha
	for ov in _obs:
		var ob: Vector3 = ov
		var oc := Vector2(ob.x, ob.y)
		aims.append(oc)
		aims.append(oc + (oc - ep).normalized() * 0.4)
		aims.append(oc + (oc - pp).normalized() * 0.9)      # explosao atras do pilar: ele desliza em direcao ao inimigo
		aims.append(oc + (oc - pp).normalized() * 0.4)
		if oc.distance_to(pp) < BOOM_R + 2.5:
			aims.append(oc.lerp(pp, 0.25))
	# dash com ricochete: testa muitas direcoes na distancia maxima (tabelas em paredes/pilares) e tacadas
	# apontadas para o espelho do inimigo em cada parede; a pontuacao decide qual caminho vale a pena
	if _stype(e, slot) == "DASH":
		var full := rng * float(e["dash_mult"]) * _dash_at(ep) * (0.5 if (e["st"].has("Slow") or e["st"].has("Chill")) else 1.0)
		for ang in 32:
			aims.append(ep + Vector2.from_angle(float(ang) * TAU / 32.0 + randf() * 0.1) * (full + 0.5))
		var to_foe := (pp - ep)
		for k in [-0.5, -0.25, 0.25, 0.5]:
			aims.append(ep + to_foe.normalized().rotated(k) * (full + 0.5))
		for ov in _obs + _pits:
			var oc2 := Vector2((ov as Vector3).x, (ov as Vector3).y)
			for k in [-0.6, 0.0, 0.6]:
				aims.append(ep + (oc2 - ep).normalized().rotated(k) * (full + 0.5))
	# skill 3 (paredes, empurrar, zona): mira nas saidas livres do rival para fecha-las / empurra-lo contra o canto
	if slot == UNIQ:
		for k in 8:
			var dv := Vector2.from_angle(float(k) * TAU / 8.0)
			if _edge_margin(pp + dv * 1.9) >= HERO_R + 0.25:
				aims.append(pp + dv * 1.6)
				aims.append(pp + dv * 2.6)
	# mira aleatoria: flancos, costas do inimigo e pontos soltos
	for k in 4:
		aims.append(pp + Vector2.from_angle(randf() * TAU) * randf_range(0.5, 3.0))
	for k in 4:
		aims.append(ep + Vector2.from_angle(randf() * TAU) * rng)
	return aims

## Dano que as acoes causam em cada pilar (indice -> dano).
func _obs_damage(acts: Array) -> Dictionary:
	var out := {}
	for i in 2:
		var oa: Dictionary = acts[i]
		if oa.is_empty():
			continue
		var od := ATK * float(_spct(_f[i], int(oa["slot"]))) / 100.0 * OBS_DMG_MULT
		if str(oa["kind"]) == "circle" or str(oa["kind"]) == "ult":
			for k in _obs.size():
				var ov: Vector3 = _obs[k]
				if _hit_point(oa, Vector2(ov.x, ov.y), ov.z):
					out[k] = float(out.get(k, 0.0)) + od
		else:
			var kk := int(oa.get("obs", -1))
			if kk >= 0 and kk < _obs.size():
				out[kk] = float(out.get(kk, 0.0)) + od
	return out

## Simula o que as magias fazem com os pilares: dano, empurrao fisico (o pilar desliza ate bater numa parede,
## noutro pilar/furo ou num heroi) e explosao. Ele so explode se a vida acabar com o dano da magia + o impacto;
## senao apenas se move. Retorna {"events": [...], "hero_hits": [...]}.
func _pillar_sim(acts: Array, s_pos: Array, ends: Array) -> Dictionary:
	var out := {"events": [], "hero_hits": []}
	if _obs.is_empty():
		return out
	var dmg := {}
	var push := {}
	for i in 2:
		var oa: Dictionary = acts[i]
		if oa.is_empty():
			continue
		var od := ATK * float(_spct(_f[i], int(oa["slot"]))) / 100.0 * OBS_DMG_MULT
		var kind := str(oa["kind"])
		var caster: Vector2 = s_pos[i]
		var hits: Array = []
		if kind == "circle" or kind == "ult":
			for k in _obs.size():
				var ov: Vector3 = _obs[k]
				var oc := Vector2(ov.x, ov.y)
				if _hit_point(oa, oc, ov.z):
					var dr := oc - caster
					if kind == "circle":
						dr = oc - (oa["a"] as Vector2)
						if dr.length() < 0.05:
							dr = oc - caster
					hits.append([k, dr, true])
		else:
			var kk := int(oa.get("obs", -1))
			if kk >= 0 and kk < _obs.size():
				var ok3: Vector3 = _obs[kk]
				var dl := (oa["b"] as Vector2) - (oa["a"] as Vector2)
				hits.append([kk, dl, kind != "dash"])           # dash causa dano mas nao empurra o pilar
		var dist := SLIDE_DIST * (1.5 if kind == "ult" else 1.0)
		for hp0 in hits:
			var k2 := int(hp0[0])
			var dv: Vector2 = hp0[1]
			if dv.length() < 0.01:
				dv = Vector2(0, -1)
			dmg[k2] = float(dmg.get(k2, 0.0)) + od
			if bool(hp0[2]):
				push[k2] = (push.get(k2, Vector2.ZERO) as Vector2) + dv.normalized() * dist
			elif not push.has(k2):
				push[k2] = Vector2.ZERO
	var events: Array = []
	var struck := {}
	var ks: Array = dmg.keys()
	ks.sort()
	for k in ks:
		var ov2: Vector3 = _obs[k]
		var c := Vector2(ov2.x, ov2.y)
		var r := ov2.z
		var pv: Vector2 = push.get(k, Vector2.ZERO)
		var pl := pv.length()
		var to := c
		var hit := ""
		var hidx := -1
		if pl > 0.01:
			var dir := pv / pl
			var t := 0.0
			var last := c
			while t < pl and hit == "":
				t = minf(pl, t + 0.15)
				var q := c + dir * t
				if _edge_margin(q) < r:
					hit = "wall"
				if hit == "":
					for j in _obs.size():
						if j == k:
							continue
						var oj: Vector3 = _obs[j]
						if q.distance_to(Vector2(oj.x, oj.y)) < r + oj.z:
							hit = "pillar"
							hidx = j
							break
				if hit == "":
					for pj in _pits:
						var pv3: Vector3 = pj
						if q.distance_to(Vector2(pv3.x, pv3.y)) < r + pv3.z:
							hit = "pit"
							break
				if hit == "":
					for hh in 2:
						if (ends[hh] as Vector2).distance_to(q) < r + HERO_R:
							hit = "hero"
							hidx = hh
							break
				if hit == "":
					last = q
			to = last
		var impact := IMPACT_DMG if hit != "" else 0.0
		if hit == "pillar":
			struck[hidx] = float(struck.get(hidx, 0.0)) + IMPACT_DMG * 0.6
		var nhp := float(_obs_hp[k]) - float(dmg[k]) - impact
		events.append({"k": k, "hp": nhp, "from": c, "to": to, "pos": to, "r": r, "boom": nhp <= 0.0, "el": _obs_el[k], "hit": hit, "hidx": hidx, "spell": float(dmg[k])})
	for j in struck:
		var found := false
		for ev in events:
			var evd: Dictionary = ev
			if int(evd["k"]) == int(j):
				evd["hp"] = float(evd["hp"]) - float(struck[j])
				evd["boom"] = float(evd["hp"]) <= 0.0
				found = true
		if not found:
			var oj2: Vector3 = _obs[int(j)]
			var nh2 := float(_obs_hp[int(j)]) - float(struck[j])
			events.append({"k": int(j), "hp": nh2, "from": Vector2(oj2.x, oj2.y), "to": Vector2(oj2.x, oj2.y), "pos": Vector2(oj2.x, oj2.y), "r": oj2.z, "boom": nh2 <= 0.0, "el": _obs_el[int(j)], "hit": "", "hidx": -1, "spell": 0.0})
	var hero_hits: Array = []
	for ev2 in events:
		var e2: Dictionary = ev2
		if str(e2["hit"]) == "hero" and not bool(e2["boom"]):
			hero_hits.append({"i": int(e2["hidx"]), "dmg": IMPACT_HERO})
	out["events"] = events
	out["hero_hits"] = hero_hits
	return out

## Valor (para `me`) do que a rodada provoca nos pilares: explosoes em cima do inimigo e pilares batendo nele.
func _boom_score(acts: Array, ends: Array, me: int) -> float:
	var sc := 0.0
	var op := 1 - me
	var s_pos: Array = [_f[0]["pos"], _f[1]["pos"]]
	var sim := _pillar_sim(acts, s_pos, ends)
	for ev in sim["events"]:
		var evd: Dictionary = ev
		var c: Vector2 = evd["pos"]
		var el: String = evd["el"]
		var extra: float = {"fire": 45.0, "water": 40.0, "earth": 140.0, "air": 35.0}[el]
		var val := BOOM_DMG + extra
		if bool(evd["boom"]):
			for i in 2:
				if (ends[i] as Vector2).distance_to(c) <= BOOM_R:
					sc += val * (1.4 if i != me else -1.3)
		else:
			if (ends[op] as Vector2).distance_to(c) <= BOOM_R + 0.8:
				sc += float(evd["spell"]) * 0.25          # pilar machucado perto do inimigo
			if str(evd["hit"]) == "hero":
				sc += IMPACT_HERO * (1.0 if int(evd["hidx"]) == op else -1.0)
	return sc

## Jogadas provaveis do oponente de `me`.
func _player_samples(me: int) -> Array:
	var op := 1 - me
	var p: Dictionary = _f[op]
	var ep: Vector2 = _f[me]["pos"]
	var pp: Vector2 = p["pos"]
	var out: Array = []
	if _blocked(p):
		out.append({"w": 1.0, "plan": {"slot": -1, "aim": Vector2.ZERO}})
		return out
	for s in NSLOT:
		if not _can_use(p, s):
			continue
		var t := _stype(p, s)
		out.append({"w": 3.0, "plan": {"slot": s, "aim": ep}})
		for k in [-2.0, 2.0]:
			out.append({"w": 1.0, "plan": {"slot": s, "aim": ep + (ep - pp).normalized().orthogonal() * k}})
		if t == "DASH":
			for ang in 6:
				out.append({"w": 0.7, "plan": {"slot": s, "aim": pp + Vector2.from_angle(float(ang) * TAU / 6.0) * _srange(p, s)}})
	return out

## Pensa as jogadas da IA aos poucos (fatias de ~8 ms por quadro) e so depois comeca a rodada: sem travadas.
func _round_async(player_plan: Dictionary, both_ai: bool) -> void:
	if _ai_busy:
		return
	_ai_busy = true
	var tok := _battle_tok
	var p0: Dictionary = player_plan
	_fast_plan = both_ai
	if both_ai:
		p0 = await _ai_plan(0)
	var p1: Dictionary = await _ai_plan(1)
	_ai_busy = false
	if tok != _battle_tok or _f.is_empty() or _state != PLAN:
		return
	_begin_round([p0, p1])

func _ai_plan(me: int) -> Dictionary:
	var e: Dictionary = _f[me]
	var op := 1 - me
	if _blocked(e):
		return {"slot": -1, "aim": Vector2.ZERO}
	var samples := _player_samples(me)
	if _fast_plan and samples.size() > 8:           # IA vs IA: as amostras principais bastam
		var keep: Array = []
		var rest: Array = []
		for smp0 in samples:
			if float((smp0 as Dictionary)["w"]) >= 3.0:
				keep.append(smp0)
			else:
				rest.append(smp0)
		var stp := maxi(1, int(rest.size() / maxi(1, 8 - keep.size())))
		var ri := 0
		while keep.size() < 8 and ri < rest.size():
			keep.append(rest[ri])
			ri += stp
		samples = keep
	var slice_us := 28000 if _fast_plan else 8000
	var base_pin: Dictionary = {}                   # pontuacao de encurralamento sem movimento: igual para todas as miras
	var s_pos: Array = [_f[0]["pos"], _f[1]["pos"]]
	var aggr := float(e["ai_aggr"]) * (1.25 + 0.3 * float(_stall))   # parado sem dano? fica mais furioso
	var dash_love := float(e["ai_dash"])
	var noise := float(e["ai_noise"]) * 0.6
	var close_d := maxf(1.4, float(e["ai_close"]) - 0.7 * float(_stall))
	var wdef := (1.0 + (1.0 - float(e["hp"]) / HP_MAX) * 0.6) * 0.65
	var foe_hp := float(_f[op]["hp"])
	var mood := randf()                       # humor da rodada: as vezes so quer se mexer
	var cands: Array = []
	_slice_t0 = Time.get_ticks_usec()
	for slot in NSLOT:
		if not _can_use(e, slot):
			continue
		var is_dash := _stype(e, slot) == "DASH"
		var gain := _est_dmg(me, slot)
		var bonus := _effect_bonus(me, slot)
		var aims_all: Array = _ai_aims(me, slot)
		if _fast_plan and aims_all.size() > 28:     # IA vs IA: metade das miras alem das principais
			var thin: Array = aims_all.slice(0, 14)
			for ai2 in range(14, aims_all.size(), 2):
				thin.append(aims_all[ai2])
			aims_all = thin
		var slot_t0 := Time.get_ticks_usec()
		for aim0 in aims_all:
			if _fast_plan and Time.get_ticks_usec() - slot_t0 > 450000:      # teto de tempo por habilidade
				break
			if Time.get_ticks_usec() - _slice_t0 > slice_us:       # passou da fatia: deixa o jogo desenhar um quadro e continua
				await get_tree().process_frame
				_slice_t0 = Time.get_ticks_usec()
			var aim: Vector2 = aim0 if is_dash else _in_arena(aim0, 0.0)   # dash pode mirar alem da parede (ricochete)
			var total := 0.0
			var wsum := 0.0
			for smp_i in samples.size():
				var sd: Dictionary = samples[smp_i]
				var plan: Dictionary = sd["plan"]
				var acts: Array = [{}, {}]
				if int(plan["slot"]) >= 0:
					acts[op] = _shape(op, int(plan["slot"]), plan["aim"])
				acts[me] = _shape(me, slot, aim)
				var geo := _geometry(acts, s_pos)
				var landed: Array = geo["landed"]
				var ends: Array = geo["e"]
				var sc := _boom_score(acts, ends, me) + _env_score(ends, me)
				# aprisionar: o rival com poucas saidas (canto, entre paredes/pilares, com o meu corpo na frente) vale muito;
				# paredes novas, empurrao contra o canto e dashes que o encostam entram na conta; ficar encurralado custa
				if _stall >= 2 and not _obs.is_empty():
					# impasse: bater nos blocos de parede abre caminho (so conta os blocos de parede)
					var am: Array = [{}, {}]
					am[me] = acts[me]
					var odm: Dictionary = _obs_damage(am)
					var wbk := 0
					for ok2 in odm.keys():
						if int(ok2) < _obs_grp.size() and int(_obs_grp[int(ok2)]) >= 0:
							wbk += 1
					sc += float(mini(wbk, 3)) * 28.0 * float(mini(_stall, 4))
				var wblocks: Array = _wall_blocks_for(me, acts[me], s_pos) if slot == UNIQ else []
				var foe_end: Vector2 = ends[op]
				var my_end: Vector2 = ends[me]
				if slot == UNIQ and bool(landed[me]):
					var fxn := _s3_fx(e)
					if fxn == "push":
						foe_end = _in_arena(foe_end + (foe_end - my_end).normalized() * PUSH_DIST, 0.9)
					elif fxn == "pull":
						foe_end = foe_end.lerp(my_end, 0.5)
				var pin := 0.0
				var selfpin := 0.0
				if slot != UNIQ and not is_dash and base_pin.has(smp_i):
					pin = float(base_pin[smp_i][0])
					selfpin = float(base_pin[smp_i][1])
				else:
					pin = 1.0 - _open_frac(foe_end, wblocks + [Vector3(my_end.x, my_end.y, HERO_R)])
					selfpin = 1.0 - _open_frac(my_end, wblocks)
					if slot != UNIQ and not is_dash:
						base_pin[smp_i] = [pin, selfpin]
				sc += pin * 70.0 * minf(aggr, 2.0) - selfpin * 30.0
				if slot == UNIQ and _s3_fx(e) == "zone" and foe_end.distance_to((acts[me] as Dictionary).get("a", foe_end)) <= 1.9:
					sc += 45.0 * pin             # zona em cima de um rival sem saida
				if bool(landed[me]):
					sc += (gain + bonus) * aggr
					if gain >= foe_hp:
						sc += 250.0                 # da pra matar: vai com tudo
				if bool(landed[op]) and int(plan["slot"]) >= 0:
					sc -= _est_dmg(op, int(plan["slot"])) * wdef
				if is_dash:
					var mp: Array = (acts[me] as Dictionary).get("pts", [])
					if mp.size() > 2:
						sc += 8.0 * dash_love                  # gosta de tabelar: chega por onde o inimigo nao espera
						if bool(landed[me]):
							sc += 22.0 * dash_love             # acerto pelo ricochete vale mais
					var dist: float = (ends[me] as Vector2).distance_to(ends[op])
					sc += (14.0 + 10.0 * dash_love) - absf(dist - close_d) * 4.0 * dash_love
				var w := float(sd["w"])
				total += sc * w
				wsum += w
			var score := total / maxf(wsum, 0.001)
			score += randf_range(-1.0, 1.0) * 45.0 * noise
			if is_dash:
				score += 30.0 + 16.0 * dash_love     # o impulso do dash vale o golpe seguinte
				if mood > 0.45:
					score += 18.0 * dash_love        # dashes em quase toda rodada
			if _stype(e, slot) == "ULTIMATE":
				score += 10.0
			cands.append({"score": score, "slot": slot, "aim": aim})
	if cands.is_empty():
		return {"slot": -1, "aim": Vector2.ZERO}
	cands.sort_custom(func(x, y): return float(x["score"]) > float(y["score"]))
	var pick := 0
	if randf() < float(e.get("ai_sloppy", 0.0)):
		pick = randi() % mini(4, cands.size())   # ocasionalmente a 2a, 3a ou 4a melhor
	if randf() < float(e.get("ai_blunder", 0.0)):
		pick = randi() % cands.size()            # guardioes fracos: as vezes jogam qualquer coisa
	# sem impulso ativo, em boa parte das rodadas prefere o melhor dash (para engatar o golpe forte depois)
	if not bool(e.get("mom", false)) and randf() < 0.45 * (1.0 - 2.0 * float(e.get("ai_blunder", 0.0))):
		for k in cands.size():
			if _stype(e, int(cands[k]["slot"])) == "DASH":
				pick = k
				break
	var chosen: Dictionary = cands[pick]
	return {"slot": int(chosen["slot"]), "aim": chosen["aim"]}

# ---------- regras ----------

## Forma da habilidade de acordo com o tipo: dash (linha ate o destino), line (projetil) ou circle (area).
func _shape(i: int, slot: int, aim: Vector2) -> Dictionary:
	var fi: Dictionary = _f[i]
	var p: Vector2 = fi["pos"]
	var op: Vector2 = _f[1 - i]["pos"]
	var t := _stype(fi, slot)
	var d := aim - p
	if d.length() < 0.2:
		d = op - p
	if d.length() < 0.01:
		d = Vector2(0, -1)
	var st: Dictionary = fi["st"]
	if t == "DASH":
		var rng := _srange(fi, slot) * float(fi["dash_mult"]) * _dash_at(p) * (0.5 if (st.has("Slow") or st.has("Chill")) else 1.0)
		var dp := _dash_path(p, d, minf(d.length(), rng))
		return {"kind": "dash", "a": p, "b": dp["end"], "pts": dp["pts"], "r": 0.0, "type": t, "slot": slot, "owner": i, "obs": int(dp["obs"])}
	if t == "STUN":
		var lend := _clip_path(p, p + d.normalized() * _srange(fi, slot), 0.1)
		return {"kind": "line", "a": p, "b": lend, "r": 0.4, "type": t, "slot": slot, "owner": i, "obs": _clip_hit}
	var is_ult := t == "ULTIMATE"
	var rng2 := _srange(fi, slot)
	if slot == UNIQ:
		return _s3_shape(i, slot, p, d, rng2)
	if is_ult:
		return _ult_shape(i, slot, p, d, rng2)
	var c := p + d.normalized() * minf(d.length(), rng2)
	return {"kind": "circle", "a": c, "b": c, "r": ULT_R if is_ult else STATUS_R, "type": t, "slot": slot, "owner": i}

## Formato da skill 3 (unico por classe): usa as mesmas formas da ultimate, em tamanho menor.
func _s3_shape(i: int, slot: int, p: Vector2, d: Vector2, rng: float) -> Dictionary:
	var kit: Dictionary = (_f[i]["cls"] as Dictionary).get("s3", {})
	var shp := str(kit.get("shape", "circle"))
	var dir := d.normalized()
	var perp := dir.orthogonal()
	var c := p + dir * minf(d.length(), rng)
	var sh := {"kind": "ult", "a": c, "b": c, "r": 1.0, "type": "STATUS", "slot": slot, "owner": i, "u": shp}
	match shp:
		"circle":
			sh["kind"] = "circle"
			sh["r"] = 1.9
		"ring":
			sh["a"] = p
			sh["b"] = p
			sh["R"] = 2.4
			sh["w"] = 0.5
		"beam":
			sh["a"] = p
			sh["b"] = p + dir * 8.0
			sh["w"] = 0.4
			sh["segs"] = [[p, p + dir * 8.0]]
		"wall":
			sh["w"] = 0.6
			sh["segs"] = [[c - perp * 2.6, c + perp * 2.6]]
		"cross":
			sh["w"] = 0.38
			sh["segs"] = [[c - dir * 2.6, c + dir * 2.6], [c - perp * 2.6, c + perp * 2.6]]
		"cone":
			sh["a"] = p
			sh["b"] = p + dir * 4.6
			sh["dir"] = dir
			sh["len"] = 4.6
			sh["half"] = 0.5
		"volley":
			var cs: Array = []
			for k in 3:
				cs.append(c + Vector2.from_angle(dir.angle() + float(k) * TAU / 3.0) * 1.5)
			sh["cs"] = cs
			sh["r"] = 0.85
	return sh

func _s3_fx(fi: Dictionary) -> String:
	return str(((fi["cls"] as Dictionary).get("s3", {}) as Dictionary).get("fx", ""))

## Dash com ricochete: anda a distancia pedida e, ao bater na parede ou num pilar/furo, reflete e continua
## com o que sobrou (ate DASH_BOUNCES vezes). Retorna {pts: pontos do caminho, end: ponto final, obs: 1o obstaculo}.
const DASH_BOUNCES := 2

func _dash_path(p: Vector2, dir: Vector2, dist: float) -> Dictionary:
	var pts: Array = [p]
	var cur := p
	var d := dir.normalized() if dir.length() > 0.0001 else Vector2(0, -1)
	var rem := dist
	var bounces := 0
	var first_hit := -1
	var all: Array = _obs + _pits
	var guard := 0
	while rem > 0.001 and guard < 400:
		guard += 1
		var sl := minf(0.25, rem)
		var q := cur + d * sl
		var n := Vector2.ZERO
		var fixed := _in_arena(q, 0.5)
		if fixed.distance_to(q) > 0.001:
			n = (fixed - q).normalized()                       # normal da parede (aponta para dentro)
		else:
			for idx in all.size():
				var ov: Vector3 = all[idx]
				var oc := Vector2(ov.x, ov.y)
				if q.distance_to(oc) < ov.z + HERO_R:
					n = (q - oc).normalized() if q.distance_to(oc) > 0.0001 else -d
					if first_hit < 0:
						first_hit = idx
					break
		if n != Vector2.ZERO:
			if bounces >= DASH_BOUNCES:
				break                                           # sem mais ricochetes: para aqui
			if d.dot(n) < 0.0:
				d = (d - 2.0 * d.dot(n) * n).normalized()
			if (pts[pts.size() - 1] as Vector2).distance_to(cur) > 0.01:
				pts.append(cur)
			bounces += 1
			continue
		cur = q
		rem -= sl
	if (pts[pts.size() - 1] as Vector2).distance_to(cur) > 0.01 or pts.size() == 1:
		pts.append(cur)
	return {"pts": pts, "end": cur, "obs": first_hit}

## Ponto do caminho (lista de pontos) na fracao t (0..1) do comprimento total.
func _path_at(pts: Array, t: float) -> Vector2:
	if pts.size() < 2:
		return pts[0] if pts.size() == 1 else Vector2.ZERO
	var total := 0.0
	for k in range(1, pts.size()):
		total += (pts[k - 1] as Vector2).distance_to(pts[k])
	if total < 0.0001:
		return pts[0]
	var want := clampf(t, 0.0, 1.0) * total
	for k in range(1, pts.size()):
		var a0: Vector2 = pts[k - 1]
		var a1: Vector2 = pts[k]
		var sl := a0.distance_to(a1)
		if want <= sl or k == pts.size() - 1:
			return a0.lerp(a1, clampf(want / maxf(sl, 0.0001), 0.0, 1.0))
		want -= sl
	return pts[pts.size() - 1]

## Ponto (ao longo de a->b) onde o caminho encontra um pilar; `pad` e o raio de quem se move.
func _clip_path(a: Vector2, b: Vector2, pad: float) -> Vector2:
	_clip_hit = -1
	var all: Array = _obs + _pits
	var n := 40
	var last := a
	for k in range(1, n + 1):
		var q := a.lerp(b, float(k) / float(n))
		for idx in all.size():
			var ov: Vector3 = all[idx]
			if q.distance_to(Vector2(ov.x, ov.y)) < ov.z + pad:
				_clip_hit = idx
				return last
		last = q
	return b

func _apply_status(target: Dictionary, name: String, rounds: int) -> void:
	var st: Dictionary = target["st"]
	if target.has("ms"):
		(target["ms"] as Dictionary)["st_taken"] = int((target["ms"] as Dictionary)["st_taken"]) + 1
	if name == "Stun" and randf() < float(target.get("stun_res", 0.0)):
		return                                    # orc: resistiu ao Stun
	if TURN_LOSS.has(name):
		rounds = 1                                # status que tiram o turno duram so 1 round (nao empilha mais)
	st[name] = maxi(int(st.get(name, 0)), rounds)

func _path_len(pts: Array) -> float:
	var total := 0.0
	for k in range(1, pts.size()):
		total += (pts[k - 1] as Vector2).distance_to(pts[k])
	return total

## Pontos do caminho ate a fracao t (0..1) do comprimento (o ultimo ponto e o ponto exato de t).
func _path_upto(pts: Array, t: float) -> Array:
	var out: Array = [pts[0]]
	var want := clampf(t, 0.0, 1.0) * _path_len(pts)
	for k in range(1, pts.size()):
		var a0: Vector2 = pts[k - 1]
		var a1: Vector2 = pts[k]
		var sl := a0.distance_to(a1)
		if want <= sl + 0.0001:
			out.append(a0.lerp(a1, clampf(want / maxf(sl, 0.0001), 0.0, 1.0)))
			return out
		out.append(a1)
		want -= sl
	return out

## Herois nao se atravessam: um dash que encosta no outro heroi (parado ou em dash) para no contato e ricocheteia.
func _hero_bounce(acts: Array, s_pos: Array) -> void:
	for i in 2:
		var a: Dictionary = acts[i]
		if a.is_empty() or str(a["kind"]) != "dash":
			continue
		var o := 1 - i
		var ao: Dictionary = acts[o]
		var pts_i: Array = a.get("pts", [])
		if pts_i.size() < 2:
			continue
		var pts_o: Array = [s_pos[o]]
		if not ao.is_empty() and str(ao["kind"]) == "dash":
			pts_o = ao.get("pts", [s_pos[o]])
		var hit_t := -1.0
		for k in range(1, 41):
			var tt := float(k) / 40.0
			if _path_at(pts_i, tt).distance_to(_path_at(pts_o, tt)) < HERO_SEP:
				hit_t = tt
				break
		if hit_t <= 0.0:
			continue
		var contact := _path_at(pts_i, hit_t)
		var nrm := contact - _path_at(pts_o, hit_t)
		if nrm.length() < 0.01:
			nrm = _path_at(pts_i, maxf(hit_t - 0.05, 0.0)) - contact
		if nrm.length() < 0.01:
			nrm = Vector2(0, 1)
		nrm = nrm.normalized()
		var dir_in := contact - _path_at(pts_i, maxf(hit_t - 0.03, 0.0))
		if dir_in.length() < 0.001:
			dir_in = -nrm
		var rem := _path_len(pts_i) * (1.0 - hit_t)
		var refl := dir_in.normalized().bounce(nrm)
		var dp := _dash_path(contact, refl, clampf(rem * 0.6, 0.6, 2.0))
		var np: Array = _path_upto(pts_i, hit_t)
		var dpts: Array = dp["pts"]
		for k in range(1, dpts.size()):
			np.append(dpts[k])
		a["pts"] = np
		a["b"] = dp["end"]
		a["bumped"] = true
		a["bump"] = contact

## Movimento (dashes simultaneos) e acertos de uma rodada. Usado na resolucao e na previsao da IA.
func _geometry(acts: Array, s_pos: Array) -> Dictionary:
	# dashes atravessam os corpos; so o final da rodada separa os herois (ver _resolve)
	var e_pos: Array = [s_pos[0], s_pos[1]]
	for i in 2:
		var a: Dictionary = acts[i]
		if not a.is_empty() and a["kind"] == "dash":
			e_pos[i] = a["b"]
	var landed: Array = [false, false]
	for i in 2:
		var a: Dictionary = acts[i]
		if a.is_empty():
			continue
		var o := 1 - i
		var op: Vector2 = e_pos[o]
		var hit := false
		match str(a["kind"]):
			"dash":
				var si: Vector2 = s_pos[i]
				var ei: Vector2 = e_pos[i]
				var so: Vector2 = s_pos[o]
				var dpts: Array = a.get("pts", [si, ei])
				for k in range(0, 21):
					var tt := float(k) / 20.0
					if _path_at(dpts, tt).distance_to(so.lerp(op, tt)) <= 0.95:
						hit = true
				if bool(a.get("bumped", false)):
					hit = true                       # encostou no outro heroi: conta como acerto e ricocheteia
			"line":
				var aa: Vector2 = a["a"]
				var bb: Vector2 = a["b"]
				var cp := Geometry2D.get_closest_point_to_segment(op, aa, bb)
				hit = cp.distance_to(op) <= 0.8
				if hit:
					a["edge"] = _edge_mult(a, op, 0.4)
			"circle", "ult":
				hit = _hit_point(a, op, 0.4)
				if hit:
					a["edge"] = _edge_mult(a, op, 0.4)
		if hit and randf() < float(_f[1 - i].get("dodge", 0.0)):
			hit = false                          # anao: esquivou
			a["dodged"] = true
		landed[i] = hit
		a["hit"] = hit
	return {"e": e_pos, "landed": landed}

func _resolve(plans: Array) -> void:
	var logs: Array[String] = []
	var floaters: Array = []
	var snap: Array = [_f[0]["st"].keys(), _f[1]["st"].keys()]
	var s_pos: Array = [_f[0]["pos"], _f[1]["pos"]]
	var acts: Array = [{}, {}]
	for i in 2:
		var fi: Dictionary = _f[i]
		var pl: Dictionary = plans[i]
		var who: String = _short(fi)
		if _blocked(fi):
			logs.append("%s lost the turn (%s)." % [who, _blocked_name(fi)])
			continue
		var slot := int(pl["slot"])
		if slot < 0:
			continue
		var aim: Vector2 = pl["aim"]
		var pos: Vector2 = fi["pos"]
		var st: Dictionary = fi["st"]
		if st.has("Blind"):
			aim += Vector2.from_angle(randf() * TAU) * randf_range(1.0, 2.5)
			logs.append("%s is blinded: the aim fails." % who)
		elif st.has("Confusion"):
			aim = pos - (aim - pos)
			logs.append("%s is confused: aim is reversed." % who)
		if (_f[1 - i]["st"] as Dictionary).has("Invisible") and not st.has("Blind"):
			aim += Vector2.from_angle(randf() * TAU) * randf_range(1.2, 2.4)
			logs.append("%s cannot see the invisible rival." % who)
		acts[i] = _shape(i, slot, aim)
		acts[i]["name"] = _sname(fi, slot)
		acts[i]["aim"] = aim
	var geo := _geometry(acts, s_pos)
	var e_pos: Array = geo["e"]
	var landed: Array = geo["landed"]
	# dano e efeitos
	var dmg: Array = [0.0, 0.0]
	for i in 2:
		var a: Dictionary = acts[i]
		if a.is_empty():
			continue
		var fi: Dictionary = _f[i]
		var o := 1 - i
		var fo: Dictionary = _f[o]
		var who: String = _short(fi)
		var sk := _sname(fi, int(a["slot"]))
		var ms_i: Dictionary = fi["ms"]
		(ms_i["uses"] as Array)[int(a["slot"])] = int((ms_i["uses"] as Array)[int(a["slot"])]) + 1
		if not bool(landed[i]):
			logs.append("%s used %s and missed." % [who, sk])
			continue
		var d := _final_dmg(i, int(a["slot"]))
		var st_o: Dictionary = fo["st"]
		var edge := float(a.get("edge", 1.0))
		d = roundf(d * edge)
		if float(fi["brk_power"]) > 0.0:
			fo["brk_next"] = maxf(float(fo["brk_next"]), float(fi["brk_power"]))
		dmg[o] = float(dmg[o]) + d
		var sl_i := int(a["slot"])
		(ms_i["hits"] as Array)[sl_i] = int((ms_i["hits"] as Array)[sl_i]) + 1
		(ms_i["dmg"] as Array)[sl_i] = int((ms_i["dmg"] as Array)[sl_i]) + int(d)
		ms_i["maxhit"] = maxi(int(ms_i["maxhit"]), int(d))
		if int(ms_i["first"]) == 0:
			ms_i["first"] = _round
		(fo["ms"] as Dictionary)["last"] = {"by": i, "slot": sl_i, "dmg": int(d), "round": _round, "skill": sk}
		if (fo["st"] as Dictionary).has("Reflect"):
			var back := roundf(d * 0.4)
			dmg[i] = float(dmg[i]) + back
			logs.append("%s reflects %d damage back." % [_short(fo), int(back)])
			floaters.append({"pos": e_pos[i], "text": "-%d" % int(back), "col": Color("#ffb347")})
		var extra := ""
		var t := str(a["type"])
		var afl: Array = _sflags(fi, int(a["slot"]))
		if afl.has("STUN"):
			_apply_status(fo, "Stun", 1)
			extra = " + Stunned"
		if afl.has("STATUS") or t == "ULTIMATE":
			var cls: Dictionary = fi["cls"]
			var sts: Array = cls["statuses"]
			var durs: Array = cls["durations"]
			if t == "ULTIMATE":
				var ud: Array = cls.get("ult_durations", [])
				if not ud.is_empty():
					durs = ud
			for k in sts.size():
				var sec := float(durs[k]) if k < durs.size() else 3.0
				var rounds := clampi(ceili(sec / 3.0), 1, 3)
				if str(sts[k]) == "Confusion" or str(sts[k]) == "Paralysis":
					rounds = 1                      # confusao e paralisia sao fortes: duram so 1 round
				_apply_status(fo, str(sts[k]), rounds)
				extra += " + %s" % str(sts[k])
		if edge < 0.8:
			extra += " (edge hit, reduced damage)"
		elif edge > 0.95 and str(a["kind"]) != "dash":
			extra += " (center hit!)"
		logs.append("%s used %s: hit (-%d)%s." % [who, sk, int(d), extra])
		floaters.append({"pos": e_pos[o], "text": "-%d" % int(d), "col": Color("#ff6b6b") if o == 0 else Color("#ffe27a")})
	# pilares: dano da magia + deslize fisico; explodem so se a vida acabar com dano + impacto
	var psim := _pillar_sim(acts, s_pos, e_pos)
	var obs_events: Array = psim["events"]
	var p2: Array = [e_pos[0], e_pos[1]]
	for hh2 in psim["hero_hits"]:
		var hd: Dictionary = hh2
		var hi := int(hd["i"])
		dmg[hi] = float(dmg[hi]) + float(hd["dmg"])
		logs.append("A sliding pillar crashes into %s (-%d)." % [_short(_f[hi]), int(hd["dmg"])])
		floaters.append({"pos": e_pos[hi], "text": "-%d" % int(hd["dmg"]), "col": Color("#c9b28a")})
	for ev in obs_events:
		var evd: Dictionary = ev
		var el: String = evd["el"]
		var epos: Vector2 = evd["pos"]
		if not bool(evd["boom"]):
			if (evd["from"] as Vector2).distance_to(epos) > 0.05:
				var where := {"wall": " and hits the wall", "pillar": " and crashes into another pillar", "pit": " and crashes into the pit", "hero": " and slams into a fighter", "": ""}[str(evd["hit"])] as String
				logs.append("A %s pillar slides%s (not destroyed)." % [OBS_NAME[el], where])
			continue
		var how := {"wall": "against the wall", "pillar": "against another pillar", "pit": "against the pit", "hero": "on a fighter", "": ""}[str(evd["hit"])] as String
		logs.append("A %s pillar exploded%s!" % [OBS_NAME[el], (" " + how) if how != "" else ""])
		for i in 2:
			var hp_pos: Vector2 = e_pos[i]
			if hp_pos.distance_to(epos) > BOOM_R:
				continue
			var fo2: Dictionary = _f[i]
			dmg[i] = float(dmg[i]) + BOOM_DMG
			var ex := ""
			match el:
				"fire":
					_apply_status(fo2, "Burn", 2)
					ex = " + Burning"
				"water":
					_apply_status(fo2, "Chill", 2)
					ex = " + Chilled"
				"earth":
					_apply_status(fo2, "Stun", 1)
					ex = " + Stunned"
				"air":
					var dirp := hp_pos - epos
					if dirp.length() < 0.05:
						dirp = Vector2.from_angle(randf() * TAU)
					var dest := _in_arena(hp_pos + dirp.normalized() * PUSH_DIST, 0.9)
					dest = _clip_path(hp_pos, dest, HERO_R)
					p2[i] = dest
					ex = " + Pushed"
			logs.append("%s takes the explosion (-%d)%s." % [_short(_f[i]), int(BOOM_DMG), ex])
			floaters.append({"pos": e_pos[i], "text": "-%d" % int(BOOM_DMG), "col": OBS_COL[el]})
	var ghosts := _s3_apply(acts, landed, s_pos, e_pos, p2, dmg, logs, floaters)
	var env_ev := {}
	if _env() == "fire" and _geyser != Vector2.INF:
		env_ev = {"kind": "geyser", "pos": _geyser}
		for i in 2:
			if (e_pos[i] as Vector2).distance_to(_geyser) <= GEYSER_R:
				dmg[i] = float(dmg[i]) + GEYSER_DMG
				_apply_status(_f[i], "Burn", 2)
				logs.append("%s is caught in the lava eruption (-%d) + Burning." % [_short(_f[i]), int(GEYSER_DMG)])
				floaters.append({"pos": e_pos[i], "text": "-%d" % int(GEYSER_DMG), "col": OBS_COL["fire"]})
	if _env() == "earth" and _quake_c != Vector2.INF:
		var qstones: Array = []
		env_ev = {"kind": "quake", "c": _quake_c, "d": _quake_d, "stones": qstones}
		for i in 2:
			if _in_quake(p2[i] as Vector2):
				dmg[i] = float(dmg[i]) + QUAKE_DMG
				logs.append("%s is caught in the tremor (-%d)." % [_short(_f[i]), int(QUAKE_DMG)])
				floaters.append({"pos": p2[i], "text": "-%d" % int(QUAKE_DMG), "col": OBS_COL["earth"]})
		var qr := 0.5 * OBS_SCALE
		for qoff in [-1.6, 0.0, 1.6]:
			if _obs.size() + qstones.size() >= OBS_CAP:
				break
			var qp: Vector2 = _quake_c + _quake_d * float(qoff)
			if _stone_ok(qp, qr, [p2[0], p2[1]], qstones):
				qstones.append(Vector3(qp.x, qp.y, qr))
		if not qstones.is_empty():
			logs.append("Stones rise from the ground.")
	if _env() == "air" and _wind != Vector2.ZERO:
		env_ev = {"kind": "wind", "dir": _wind}
		for i in 2:
			var wp: Vector2 = p2[i]
			p2[i] = _clip_path(wp, _in_arena(wp + _wind, 0.9), HERO_R)
	# corpos separados: se terminaram perto demais, se afastam um do outro (reflexo)
	var sep_v: Vector2 = (p2[1] as Vector2) - (p2[0] as Vector2)
	if sep_v.length() < HERO_SEP:
		var sn := sep_v.normalized() if sep_v.length() > 0.01 else Vector2.from_angle(randf() * TAU)
		var push := (HERO_SEP - sep_v.length()) * 0.5 + 0.05
		var q0: Vector2 = p2[0]
		var q1: Vector2 = p2[1]
		p2[0] = _clip_path(q0, _in_arena(q0 - sn * push, 0.9), HERO_R)
		p2[1] = _clip_path(q1, _in_arena(q1 + sn * push, 0.9), HERO_R)
	for i in 2:
		var am: Dictionary = acts[i]
		if am.is_empty():
			continue
		if str(am["type"]) == "DASH":
			if not bool(_f[i].get("mom", false)):
				logs.append("%s gains MOMENTUM: next hit +%d%%." % [_short(_f[i]), int(MOMENTUM * 100.0)])
			_f[i]["mom"] = true
		else:
			_f[i]["mom"] = false
	for pi2 in 2:                          # posicao media na luta (centro da arena = 0,0)
		var msp: Dictionary = _f[pi2]["ms"]
		var cp: Vector2 = (p2[pi2] as Vector2) - Vector2(ARENA, ARENA) * 0.5
		msp["sx"] = float(msp["sx"]) + cp.x
		msp["sy"] = float(msp["sy"]) + cp.y
		msp["n"] = int(msp["n"]) + 1
	_stall = _stall + 1 if float(dmg[0]) + float(dmg[1]) <= 0.0 else 0
	for i in 2:
		var dg := float(dmg[i])
		_f[i]["hp"] = clampf(float(_f[i]["hp"]) - dg, 0.0, HP_MAX)
		if dg >= 0.0:
			_f[i]["in"] = float(_f[i]["in"]) + dg
		else:
			_f[i]["healed"] = float(_f[i]["healed"]) - dg           # roubo de vida: conta como cura
		_f[i]["ult"] = minf(ULT_NEED, float(_f[i]["ult"]) + maxf(dg, 0.0) / HP_MAX * 100.0 * ULT_TAKEN_K + maxf(float(dmg[1 - i]), 0.0) / HP_MAX * 100.0 * ULT_DEALT_K)
	# fim da rodada: dano por tempo, duracao dos efeitos e recargas
	for i in 2:
		var fi: Dictionary = _f[i]
		var st: Dictionary = fi["st"]
		for dname in DOTS:
			if st.has(dname):
				var dotd: float = DOT_DMG * float(fi.get("dot_mult", 1.0))
				fi["hp"] = maxf(0.0, float(fi["hp"]) - dotd)
				fi["in"] = float(fi["in"]) + dotd
				logs.append("%s suffers %s (-%d)." % [_short(fi), dname, int(round(dotd))])
				floaters.append({"pos": e_pos[i], "text": "-%d" % int(round(dotd)), "col": Color("#ff9f43")})
		if float(fi["heal"]) > 0.0 and float(fi["hp"]) > 0.0 and float(fi["hp"]) < HP_MAX:
			var before := float(fi["hp"])
			fi["hp"] = minf(HP_MAX, before + float(fi["heal"]))
			var got := int(round(float(fi["hp"]) - before))
			fi["healed"] = float(fi["healed"]) + float(got)
			logs.append("%s heals (+%d)." % [_short(fi), got])
			floaters.append({"pos": e_pos[i], "text": "+%d" % got, "col": Color("#5be3a0")})
		fi["brk"] = fi["brk_next"]
		fi["brk_next"] = 0.0
		var snapi: Array = snap[i]
		for k in st.keys():
			if DOTS.has(k) or snapi.has(k):
				st[k] = int(st[k]) - 1
				if int(st[k]) <= 0:
					st.erase(k)
		fi["ult"] = minf(ULT_NEED, float(fi["ult"]) + ULT_PASSIVE)
		var cd: Array = fi["cd"]
		for k in NSLOT:
			cd[k] = maxi(int(cd[k]) - 1, 0)
		var a: Dictionary = acts[i]
		if not a.is_empty():
			var sl := int(a["slot"])
			cd[sl] = _scd(fi, sl)
			if sl == UNIQ and _s3_fx(fi) == "haste":
				cd[0] = 0                          # skill 3 "haste": o stun fica pronto de novo
			if sl == 2:
				fi["ult"] = 0.0
		fi["pos"] = p2[i]
	var shapes: Array = []
	for i in 2:
		if not acts[i].is_empty():
			shapes.append(acts[i])
	shapes.append_array(ghosts)
	_res = {"s": s_pos, "e": e_pos, "shapes": shapes, "floaters": floaters, "logs": logs, "obs": obs_events, "p2": p2, "env": env_ev}

## Projetil tematico em voo do lutador ate o alvo da magia (usa o perfil visual da classe; a skill 3 muda conforme a forma).
var _prof_cache: Dictionary = {}

func _draw_flight(a: CanvasItem, d: Dictionary, k: float) -> void:
	var o := int(d["owner"])
	var fi: Dictionary = _f[o]
	var cname := str(fi["cname"])
	if not _prof_cache.has(cname):
		_prof_cache[cname] = SpellFx.profile_for(cname)
	var prof: Dictionary = (_prof_cache[cname] as Dictionary)
	var u := str(d.get("u", ""))
	if int(d.get("slot", -1)) == UNIQ:
		prof = prof.duplicate()
		prof["proj"] = str({"circle": "lob", "cone": "vortex", "beam": "beam", "cross": "blade", "wall": "shard", "volley": "star", "ring": "ring"}.get(u, "orb"))
	elif str(d["type"]) == "ULTIMATE":
		prof = prof.duplicate()
		prof["proj"] = "star" if str(prof["proj"]) != "beam" else "beam"
	var from_p: Vector2 = _res["s"][o] if _res.has("s") else fi["pos"]
	var to_p: Vector2 = d["b"] if str(d["kind"]) == "line" else d["a"]
	if from_p.distance_to(to_p) < 0.9:
		return
	var pxs := maxf(2.0, _px * 0.09)
	SpellFx.draw_proj(a, prof, _pp(from_p), _pp(to_p), k, _fx.clock, pxs)

## Ponto livre para um heroi: dentro da arena e fora de obstaculos/buracos.
func _hit_free(p: Vector2) -> bool:
	if _edge_margin(p) < HERO_R + 0.3:
		return false
	for ob in _obs + _pits:
		var ov: Vector3 = ob
		if p.distance_to(Vector2(ov.x, ov.y)) < ov.z + HERO_R + 0.02:
			return false
	return true

## Cria uma parede reta de 5 blocos (obstaculo) centrada em `center`, na direcao `perp`. Retorna quantos blocos nasceram.
func _make_wall(fi: Dictionary, center: Vector2, perp: Vector2, p2: Array, length: float, wr: float) -> int:
	if fi.has("ms"):
		(fi["ms"] as Dictionary)["walls"] = int((fi["ms"] as Dictionary)["walls"]) + 1
	var made := 0
	var wel := _dom_el(fi)
	_wall_n += 1
	var wgid := _wall_n
	var n := clampi(int(round(length / (wr * 2.0))), 2, 7)       # parede maior = mais blocos
	var step := length / float(n)
	for k in n:
		var wp: Vector2 = center + perp * (float(k) - float(n - 1) * 0.5) * step
		if _obs.size() >= OBS_CAP + 7 or _edge_margin(wp) < wr + 0.15:
			continue
		var okp := true
		for ob in _obs + _pits:
			var ov: Vector3 = ob
			if wp.distance_to(Vector2(ov.x, ov.y)) < wr + ov.z - 0.1:
				okp = false
		if okp:
			_obs.append(Vector3(wp.x, wp.y, wr))
			_obs_hp.append(OBS_HP)
			_obs_off.append(Vector2.ZERO)
			_obs_el.append(wel)
			_obs_grp.append(wgid)
			made += 1
	if made > 0:
		_walls[wgid] = {"dir": perp, "t0": _fx.clock}
		# parede nasceu em cima de um heroi: a parede fica inteira e o heroi e empurrado para fora (para o lado em que ja estava)
		var nrmw := perp.normalized().orthogonal()
		for hi in 2:
			for oi in range(_obs.size() - made, _obs.size()):
				var wb: Vector3 = _obs[oi]
				var wc := Vector2(wb.x, wb.y)
				var hp0: Vector2 = p2[hi]
				if hp0.distance_to(wc) >= wb.z + HERO_R + 0.05:
					continue
				var side_s := signf((hp0 - wc).dot(nrmw))
				if side_s == 0.0:
					side_s = 1.0 if hi == 0 else -1.0
				var np: Vector2 = wc + nrmw * side_s * (wb.z + HERO_R + 0.3)
				if not _hit_free(np):
					np = wc - nrmw * side_s * (wb.z + HERO_R + 0.3)
				p2[hi] = _in_arena(np, 0.6)
				break
	return made

## Elemento dominante de um lutador, no formato dos pilares ("fire", "water", ...).
func _dom_el(fi: Dictionary) -> String:
	var fr: Dictionary = fi["fr"]
	var best := "Fire"
	var bv := -1.0
	for k in ["Fire", "Water", "Earth", "Air"]:
		if float(fr.get(k, 0.0)) > bv:
			bv = float(fr.get(k, 0.0))
			best = k
	return str(best).to_lower()

## Efeitos especiais da skill 3 (cada classe tem um): mexem em posicoes, vida, status, zonas, pilares e clone.
## Retorna as sombras do clone (formas extras) desta rodada.
func _s3_apply(acts: Array, landed: Array, s_pos: Array, e_pos: Array, p2: Array, dmg: Array, logs: Array, floaters: Array) -> Array:
	var ghosts: Array = []
	# 1) clone criado na rodada anterior repete a acao, vindo do lado oposto
	for i in 2:
		var fi: Dictionary = _f[i]
		if not fi.has("clone"):
			continue
		var cp: Vector2 = fi["clone"]
		fi.erase("clone")
		var a0: Dictionary = acts[i]
		if a0.is_empty() or str(a0["kind"]) == "dash":
			continue
		var o := 1 - i
		var slot0 := int(a0["slot"])
		var saved: Vector2 = fi["pos"]
		fi["pos"] = cp
		var aim0: Vector2 = a0.get("aim", saved)
		var g := _shape(i, slot0, cp - (aim0 - saved))
		fi["pos"] = saved
		var gh := false
		var op: Vector2 = e_pos[o]
		if str(g["kind"]) == "line":
			var cl := Geometry2D.get_closest_point_to_segment(op, g["a"], g["b"])
			gh = cl.distance_to(op) <= 0.8
		elif str(g["kind"]) == "circle" or str(g["kind"]) == "ult":
			gh = _hit_point(g, op, 0.4)
		if gh:
			g["edge"] = _edge_mult(g, op, 0.4)
		g["hit"] = gh
		g["ghost"] = true
		g["org"] = cp
		g["name"] = "Clone"
		ghosts.append(g)
		if gh:
			var gd := roundf(_final_dmg(i, slot0) * 0.6 * float(g.get("edge", 1.0)))
			dmg[o] = float(dmg[o]) + gd
			logs.append("%s's clone strikes from the other side (-%d)." % [_short(fi), int(gd)])
			floaters.append({"pos": e_pos[o], "text": "-%d" % int(gd), "col": Color("#c9a0ff")})
	# 2) efeitos da skill 3 usada nesta rodada
	for i in 2:
		var a: Dictionary = acts[i]
		if a.is_empty() or int(a["slot"]) != UNIQ:
			continue
		var fi: Dictionary = _f[i]
		var o := 1 - i
		var fo: Dictionary = _f[o]
		var hit := bool(landed[i])
		var fx := _s3_fx(fi)
		var who := _short(fi)
		var note := ""
		var u := str(a.get("u", "circle"))
		var center: Vector2 = a["b"] if (u == "beam" or u == "cone") else a["a"]
		if u == "wall" and fx != "wall_el":          # forma "parede": alem do efeito, sobe uma parede de verdade na arena
			var sgs: Array = a.get("segs", [])
			if not sgs.is_empty():
				var sg: Array = sgs[0]
				var wdv: Vector2 = (sg[1] as Vector2) - (sg[0] as Vector2)
				if wdv.length() > 0.1 and _make_wall(fi, center, wdv.normalized(), p2, minf(wdv.length(), 5.6), 0.55) > 0:
					note = "a %s wall rises" % _dom_el(fi)
		match fx:
			"pull":
				if hit:
					var v: Vector2 = (p2[i] as Vector2) - (p2[o] as Vector2)
					var mv := maxf(0.0, minf(2.4, v.length() - HERO_SEP - 0.1))
					if mv > 0.05:
						p2[o] = _clip_path(p2[o], (p2[o] as Vector2) + v.normalized() * mv, HERO_R)
						note = "%s is pulled in" % _short(fo)
			"push":
				if hit:
					var pv: Vector2 = (p2[o] as Vector2) - (p2[i] as Vector2)
					if pv.length() < 0.05:
						pv = Vector2.from_angle(randf() * TAU)
					var dest := _in_arena((p2[o] as Vector2) + pv.normalized() * PUSH_DIST, 0.9)
					p2[o] = _clip_path(p2[o], dest, HERO_R)
					note = "%s is thrown back" % _short(fo)
			"swap":
				if hit:
					var tmp: Vector2 = p2[i]
					p2[i] = p2[o]
					p2[o] = tmp
					note = "%s and %s swap places" % [who, _short(fo)]
			"blink":
				var bv: Vector2 = (p2[o] as Vector2) - (s_pos[i] as Vector2)
				if bv.length() < 0.05:
					bv = Vector2(0, -1)
				var bd := _in_arena((p2[o] as Vector2) + bv.normalized() * 1.7, 0.9)
				p2[i] = _clip_path(p2[i], bd, HERO_R)
				note = "%s teleports behind the rival" % who
			"zone":
				var cls: Dictionary = fi["cls"]
				var pal: Array = fi["cols"]
				_zones.append({"c": center, "r": 1.7, "owner": i, "left": 2, "col": pal[2], "st": str((cls["statuses"] as Array)[0]) if not (cls["statuses"] as Array).is_empty() else ""})
				note = "a zone stays on the ground for 2 rounds"
			"wall_el":
				var dirw: Vector2 = (center - (s_pos[i] as Vector2))
				if dirw.length() < 0.1:
					dirw = (p2[o] as Vector2) - (p2[i] as Vector2)
				if _make_wall(fi, center, dirw.normalized().orthogonal(), p2, 3.6, 0.5) > 0:
					note = "a %s wall rises" % _dom_el(fi)
			"leech":
				if hit:
					var heal := roundf(_final_dmg(i, UNIQ) * 0.5)
					dmg[i] = float(dmg[i]) - heal
					floaters.append({"pos": e_pos[i], "text": "+%d" % int(heal), "col": Color("#5be3a0")})
					note = "%s heals %d" % [who, int(heal)]
			"shield":
				_apply_status(fi, "Shield", 1)
				note = "%s is shielded (-40%% damage next round)" % who
			"invis":
				_apply_status(fi, "Invisible", 1)
				note = "%s turns invisible" % who
			"reflect":
				_apply_status(fi, "Reflect", 1)
				note = "%s reflects damage next round" % who
			"drain":
				if hit:
					var tk := minf(40.0, float(fo["ult"]))
					fo["ult"] = float(fo["ult"]) - tk
					fi["ult"] = minf(ULT_NEED, float(fi["ult"]) + tk)
					if tk > 0.0:
						note = "%s steals %d ultimate charge" % [who, int(tk)]
			"cleanse":
				(fi["st"] as Dictionary).clear()
				note = "%s clears all effects" % who
			"clone":
				fi["clone"] = _in_arena((p2[o] as Vector2) * 2.0 - (p2[i] as Vector2), 0.9)
				note = "a clone appears on the opposite side"
			"haste":
				note = "%s's stun will be ready" % who
			"aura":
				fi["aura"] = 2                     # aura: fere o rival perto de quem lancou, neste e no proximo fim de rodada
				note = "an aura surrounds %s for 2 rounds" % who
		if note != "":
			logs.append("%s: %s." % [_sname(fi, UNIQ), note])
	# 2b) auras ativas: ferem o rival que estiver perto do dono no fim da rodada
	for ai in 2:
		var fa: Dictionary = _f[ai]
		if int(fa.get("aura", 0)) <= 0:
			continue
		var ao := 1 - ai
		if (p2[ao] as Vector2).distance_to(p2[ai]) <= AURA_R:
			dmg[ao] = float(dmg[ao]) + AURA_DMG
			logs.append("%s is burned by %s's aura (-%d)." % [_short(_f[ao]), _short(fa), int(AURA_DMG)])
			floaters.append({"pos": p2[ao], "text": "-%d" % int(AURA_DMG), "col": (fa["cols"][2] as Color).lightened(0.2)})
		fa["aura"] = int(fa["aura"]) - 1
	# 3) zonas no chao: ferem quem esta dentro (os dois) no fim da rodada
	var zi := _zones.size() - 1
	while zi >= 0:
		var z: Dictionary = _zones[zi]
		for tgt in 2:                                       # a zona fere os dois, inclusive quem a criou
			if (p2[tgt] as Vector2).distance_to(z["c"]) <= float(z["r"]) + 0.3:
				dmg[tgt] = float(dmg[tgt]) + 45.0
				if str(z["st"]) != "":
					_apply_status(_f[tgt], str(z["st"]), 1)
				logs.append("%s is caught in the zone (-45)." % _short(_f[tgt]))
				floaters.append({"pos": p2[tgt], "text": "-45", "col": z["col"]})
		z["left"] = int(z["left"]) - 1
		if int(z["left"]) <= 0:
			_zones.remove_at(zi)
		zi -= 1
	return ghosts

func _blocked_name(fi: Dictionary) -> String:
	var st: Dictionary = fi["st"]
	for b in BLOCKS:
		if st.has(b):
			return b
	return ""

## Ninguem pode ficar sem acao: se todas as habilidades estiverem em recarga, zera as 3 skills (a ultimate nao).
func _ensure_action(i: int) -> void:
	var fi: Dictionary = _f[i]
	if _blocked(fi):
		return
	for slot in NSLOT:
		if _can_use(fi, slot):
			return
	var cd: Array = fi["cd"]
	for slot in [0, 1, UNIQ]:
		cd[slot] = 0
	_log.append("%s had no action: skills recharged." % _short(fi))

## Saldo de i: (dano que o outro sofreu - cura dele) - (dano que i sofreu - cura de i).
func _advantage(i: int) -> float:
	var o := 1 - i
	return (float(_f[o]["in"]) - float(_f[o]["healed"])) - (float(_f[i]["in"]) - float(_f[i]["healed"]))

## Premio por partida de PVP contra a IA: vitoria = +1 token; derrota = 0. Guardioes nao contam.
## Cada partida entra no historico mostrado na Loja (ultimas 30).
const SLOT_KEYS := ["stun", "dash", "ult", "s3"]

## Resumo da luta (rodadas, quem e qual habilidade deu o nocaute, dano por habilidade) para historico e dataset.
func _match_extra() -> Dictionary:
	var ko := {"by": -1, "slot": "points", "skill": "", "dmg": 0, "round": _round}
	for v in 2:
		if float(_f[v]["hp"]) > 0.0:
			continue
		var last: Dictionary = (_f[v]["ms"] as Dictionary)["last"]
		ko["by"] = 1 - v
		if not last.is_empty() and _round - int(last["round"]) <= 1:
			ko["slot"] = str(SLOT_KEYS[int(last["slot"])])
			ko["skill"] = str(last["skill"])
			ko["dmg"] = int(last["dmg"])
		else:
			ko["slot"] = "dot_env"                 # veneno/queimadura, zona, explosao de pilar ou aura
	var ctr := Vector2(ARENA, ARENA) * 0.5
	return {"ko": ko, "ms": [_f[0]["ms"], _f[1]["ms"]], "end": [(_f[0]["pos"] as Vector2) - ctr, (_f[1]["pos"] as Vector2) - ctr], "race": [str(_f[0].get("race", "")), str(_f[1].get("race", ""))]}

const PVP_WIN_XP := 0.10                # vitoria no PVP (IA ou jogador): parcela da barra de XP do level

func _record_match(won: bool) -> void:
	var d: Dictionary = SaveGame.data
	var kind := "ia"
	var opp := str(_f[1]["cname"])
	if not _guard.is_empty():
		kind = "fusion" if str(_guard.get("kind", "")) == "fusion" else "guardian"
		opp = str(_guard["name"])
	_token_n = BaseData.arena_tokens(Idle.base_level())
	var tk := _token_n if won else 0
	Idle.add_tokens(tk)
	if won:
		d["pvp_wins"] = int(d.get("pvp_wins", 0)) + 1
		if _guard.is_empty() and not _spectate and Idle.has_owned(str(_f[0]["cname"])):
			var lv0 := int(d["owned"][str(_f[0]["cname"])]["level"])
			var gl := Idle.award_xp_pct(str(_f[0]["cname"]), PVP_WIN_XP)
			_log.append("Victory reward: +%d%% of the level XP%s." % [int(PVP_WIN_XP * 100.0), (" (+%d level)" % gl) if gl > 0 else ""])
	else:
		d["pvp_losses"] = int(d.get("pvp_losses", 0)) + 1
	var lg: Array = d.get("pvp_log", [])
	lg.push_front({"t": int(Time.get_unix_time_from_system()), "opp": opp, "kind": kind, "won": won, "rounds": _round, "tk": tk})
	while lg.size() > 30:
		lg.pop_back()
	d["pvp_log"] = lg
	_token_won = won
	SaveGame.save_game(true)

func _finish_round() -> void:
	var php := float(_f[0]["hp"])
	var ehp := float(_f[1]["hp"])
	var over := php <= 0.0 or ehp <= 0.0 or _round >= MAX_ROUNDS
	if not over:
		_roll_env()
	if over:
		_state = OVER
		if ehp <= 0.0 and php > 0.0:
			_result_text = "VICTORY!"
		elif php <= 0.0 and ehp > 0.0:
			_result_text = "DEFEAT"
		else:
			# tempo esgotado ou os dois cairam: vence quem tem o melhor saldo de dano
			# (dano causado - dano sofrido, com cura contando como dano negativo); nunca empata
			var adv := _advantage(0)
			if absf(adv) < 0.001:
				adv = php - ehp                                  # 1o desempate: mais vida
			if absf(adv) < 0.001:
				adv = float(_f[1]["in"]) - float(_f[0]["in"])    # 2o: mais dano causado
			if absf(adv) < 0.001:
				adv = 1.0 if randf() < 0.5 else -1.0             # 3o: sorteio
			_result_text = ("VICTORY on points! (%+d)" if adv > 0.0 else "DEFEAT on points (%+d)") % int(round(_advantage(0)))
		var sc: Array = _score["spec" if _spectate else "pvp"]
		if _result_text.begins_with("VIC"):
			sc[0] = int(sc[0]) + 1
		elif _result_text.begins_with("DEFEAT"):
			sc[1] = int(sc[1]) + 1
		else:
			sc[2] = int(sc[2]) + 1   # nao ocorre mais (sem empate)
		if not _spectate and _guard.is_empty():      # guardioes nao dao token
			_record_match(_result_text.begins_with("VIC"))
		if _guard.is_empty():                        # dataset de estatisticas (so lutas normais; guardioes ficam de fora)
			MatchLog.record(_f[0], _f[1], str(_ult_pat(_f[0])["id"]), str(_ult_pat(_f[1])["id"]), 0 if _result_text.begins_with("VIC") else 1,
				_round, "points" in _result_text, "ai" if _spectate else "pvp", _env(), _obs.size(), _match_extra())
		if not _guard.is_empty():
			if _result_text.begins_with("VIC"):
				_guard["won"] = true
				if str(_guard.get("kind", "")) == "fusion":
					_result_text = "FUSION GUARDIAN DEFEATED!"
					fusion_won.emit(str(_guard["cname"]), _guard["seq"])
				else:
					_result_text = "GUARDIAN DEFEATED!"
					guardian_won.emit(str(_guard["cname"]))
			else:
				_result_text = "THE GUARDIAN WON"
		if _spectate:
			HistoryView.record(str(_f[0]["cname"]), str(_f[1]["cname"]), 0 if _result_text.begins_with("VIC") else 1, _round, "points" in _result_text, _match_extra())
			if _result_text.begins_with("VIC"):
				_result_text = _result_text.replace("VICTORY", "%s WON" % str(_f[0]["cname"]).to_upper())
			elif _result_text.begins_with("DEFEAT"):
				_result_text = _result_text.replace("DEFEAT", "%s WON" % str(_f[1]["cname"]).to_upper())
		_win_rain = not _spectate and ("DEFEATED" in _result_text or _result_text.begins_with("VIC"))
		if _win_rain:
			_scr_flash = 1.0 if str(_guard.get("kind", "")) == "fusion" else 0.55
		if not _spectate:
			var won_fight := _result_text.begins_with("VIC") or "DEFEATED" in _result_text
			if won_fight:
				Sfx.play("jingle_win", 0.7)
			else:
				Sfx.play("jingle_lose", 0.7)
		_log.append("Fight over: " + _result_text)
		if _token_won:
			_log.append("+%d PVP token (total %d)" % [_token_n, int(SaveGame.data.get("pvp_tokens", 0))])
	else:
		_round += 1
		_state = PLAN
		_plan_t = PLAN_TIME
		for i in 2:
			_ensure_action(i)
	_vis = [_f[0]["pos"], _f[1]["pos"]]
	_refresh_ui()

## Animacoes visuais independentes do estado da luta (faixa de vida, soco de zoom, entrada do guardiao, confete).
func _visual_tick(delta: float) -> void:
	if _arena == null or _f.is_empty():
		return
	var redraw := false
	_idle_acc += delta
	if _idle_acc >= 0.033:
		_idle_acc = 0.0
		redraw = true
	if _ghost_delay > 0.0:
		_ghost_delay -= delta
	for i in 2:
		var g := float(_hp_ghost[i])
		var sh := float(_hp_shown[i])
		if g < sh:
			_hp_ghost[i] = sh
		elif g > sh and _ghost_delay <= 0.0:
			_hp_ghost[i] = maxf(sh, g - HP_MAX * 0.3 * delta)
	if _punch > 0.0:
		_punch = maxf(0.0, _punch - delta * 3.2)
	if _zoom_k > 0.0:
		_zoom_k = maxf(0.0, _zoom_k - delta * _zoom_rate)
	# sem zoom de soco: camera estavel (menos carga no iPhone). A escala do campo (esticado na largura) vem de _fit_arena.
	if _intro_t > 0.0:
		_intro_t -= delta
		if _intro_t <= 0.0:
			_refresh_ui()
	if _scr_flash > 0.0:
		_scr_flash = maxf(0.0, _scr_flash - delta * 1.5)
	if _win_rain and _state == OVER:
		var pal: Array = _f[0]["cols"]
		_fx.rain(pal, 1 if randf() < 0.6 else 2)
	if redraw:
		_arena.queue_redraw()

## Ultimate carregada: o botao pulsa em dourado e a dica da arena pisca (so na fase de planejar).
func _pulse_ult() -> void:
	if _skill_btns.size() < 3 or _f.is_empty():
		return
	var rdy := _state == PLAN and not _spectate and _started and _round >= ULT_ROUND \
			and float(_f[0].get("ult", 0.0)) >= ULT_NEED and not _skill_btns[2].disabled
	if rdy:
		var pu := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.009)
		_skill_btns[2].self_modulate = Color(1.0, 0.85 + 0.15 * pu, 0.45 + 0.4 * pu)
		if _arena != null and _sel < 0:
			_arena.queue_redraw()
	else:
		_skill_btns[2].self_modulate = Color.WHITE
	if _state == PLAN and _sel >= 0 and _arena != null and _drag:
		_arena.queue_redraw()

func _process(delta: float) -> void:
	if SaveGame.off("pvp"):      # modo texto: nenhum desenho proprio (diagnostico do WebGL no iPhone)
		return
	if not is_visible_in_tree() and not (_spectate and _started):
		return                          # IA vs IA continua rodando mesmo em outra aba
	_queue_tick(delta)
	_fx.update(delta)
	for ok in _obs_off.size():
		_obs_off[ok] = (_obs_off[ok] as Vector2) * maxf(0.0, 1.0 - delta * 7.0)
	_visual_tick(delta)
	_pulse_ult()
	if _arena != null and not _f.is_empty() and (_fx.active() or not _f[0]["st"].is_empty() or not _f[1]["st"].is_empty()):
		_arena.queue_redraw()
	if _spectate:
		delta *= float(SPEC_SPEEDS[_spec_i])
		if _cont and _state == OVER:
			_cont_t += delta
			if _cont_t >= 2.0:
				_cont_t = 0.0
				_on_prepare()
				_spec_run = true
				_plan_t = PLAN_TIME
				_refresh_ui()
			return
	if _spectate and _started and _state == PLAN:
		if not _spec_run:
			return
		_auto_t += delta
		if _auto_t >= 0.5:
			_auto_t = 0.0
			_round_async({}, true)
		return
	if _state == PLAN and _started:
		# relogio de 5 s por rodada (so contra a IA): acabou, joga o que estiver mirado ou passa a vez
		if not _spectate and not _locked() and not _f.is_empty():
			var before_t := _plan_t
			_plan_t -= delta
			for thr in [3.0, 2.0, 1.0]:
				if before_t > thr and _plan_t <= thr:
					Sfx.play("tick")
			if _plan_t <= 0.0:
				_plan_t = PLAN_TIME
				_on_plan_timeout()
		return
	if _state != RESOLVE:
		return
	if _hitstop > 0.0:
		_hitstop -= delta
		delta *= 0.1                  # pausa de impacto
	_t += delta
	var s: Array = _res["s"]
	var e: Array = _res["e"]
	var vis: Array = [s[0], s[1]]
	for seg in _seq:
		var d: Dictionary = seg["sh"]
		var o := int(d["owner"])
		var t0 := float(seg["t0"])
		var t1 := float(seg["t1"])
		if bool(seg["dash"]):
			if _t >= t0:
				var k := clampf((_t - t0) / (t1 - t0), 0.0, 1.0)
				k = k * k * (3.0 - 2.0 * k)
				vis[o] = _path_at(d.get("pts", [s[o], e[o]]), k)
				if not bool(seg["f1"]):
					seg["f1"] = true
					_fx.dust(d["a"], 8)
					Sfx.play("dash")
			if _t >= t1 and not bool(seg["f2"]):
				seg["f2"] = true
				_fx.dust(d["b"], 9)
				if bool(d.get("bumped", false)):
					_fx.burst("quake", d["bump"], 0.6, 0.8, Color("#ffffff"))
					_fx.shake = maxf(_fx.shake, 5.0)
		elif not bool(seg["f1"]) and _t >= t0 + 0.4 * (t1 - t0):
			seg["f1"] = true
			_spawn_fx_shape(d)
	if _t >= _t_dmg:
		var pp2: Array = _res["p2"]
		var kp := clampf((_t - _t_dmg) / 0.35, 0.0, 1.0)
		for o2 in 2:
			vis[o2] = (e[o2] as Vector2).lerp(pp2[o2], kp)
	_vis = vis
	if _t >= _t_dmg and not _impact_done:
		_impact_done = true
		_apply_damage_fx()
		_hp_shown = [float(_f[0]["hp"]), float(_f[1]["hp"])]
		var logs: Array = _res["logs"]
		for l in logs:
			_log.append(str(l))
		_refresh_ui()
	if _t >= _t_end:
		_finish_round()
	_arena.queue_redraw()

# ---------- desenho ----------

## Mini zoom da camera: k = forca (0..1), focus = ponto da arena, mx = zoom maximo, rate = rapidez da volta.
func _zoom_kick(k: float, focus: Vector2, mx: float = 0.08, rate: float = 3.0) -> void:
	if k >= _zoom_k or mx > _zoom_max:
		_zoom_max = mx
		_zoom_rate = rate
		_zoom_focus = focus
	_zoom_k = maxf(_zoom_k, k)

func _pp(u: Vector2) -> Vector2:
	return _off + u * _px

func _hash01(n: int) -> float:
	return float((n * 2654435761) % 1000003) / 1000003.0

func _say(pos: Vector2, text: String, align: int, width: float, size: int, col: Color, outline: int, ocol: Color) -> void:
	_texts.append({"pos": pos, "text": text, "align": align, "w": width, "size": size, "col": col, "ol": outline, "ocol": ocol})

## Textos do campo ficam numa camada acima do filtro pixelado, para continuarem nitidos.
func _on_text_draw() -> void:
	var fnt := PixelStyle.draw_font()
	for t in _texts:
		var d: Dictionary = t
		var fsz := int(d["size"])
		var wmax := float(d["w"])
		if wmax > 0.0:
			var minsz := maxi(9, int(float(fsz) * 0.55))
			while fsz > minsz and fnt.get_string_size(str(d["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x > wmax:
				fsz -= 1                                # encolhe a fonte em vez de cortar o texto
		if int(d["ol"]) > 0:
			_txt.draw_string_outline(fnt, d["pos"], Lang.tx(str(d["text"])), d["align"], d["w"], fsz, d["ol"], d["ocol"])
		_txt.draw_string(fnt, d["pos"], Lang.tx(str(d["text"])), d["align"], d["w"], fsz, d["col"])

## Poligono da arena em pixels (escalado em torno do centro); circulo = poligono de 96 lados.
func _poly_px(center: Vector2, sand_r: float, f: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if _poly.is_empty():
		for k in 96:
			out.append(center + Vector2.from_angle(TAU * float(k) / 96.0) * sand_r * f)
	else:
		for p in _poly:
			out.append(center + (p - Vector2(5, 5)) * (sand_r / 5.0) * f)
	return out

## Pontos igualmente espacados ao longo do perimetro de um poligono fechado.
func _perimeter(poly: PackedVector2Array, step: float, offset: float) -> Array:
	var pts: Array = []
	var carry := offset
	for k in poly.size():
		var a: Vector2 = poly[k]
		var b: Vector2 = poly[(k + 1) % poly.size()]
		var seg := a.distance_to(b)
		var d := carry
		while d < seg:
			pts.append(a.lerp(b, d / seg))
			d += step
		carry = d - seg
	return pts

func _on_arena_draw() -> void:
	if SaveGame.off("pvp"):      # modo texto: nenhum desenho proprio (diagnostico do WebGL no iPhone)
		return
	_texts.clear()
	var a := _arena
	var sz := a.size
	var total := minf(sz.x, sz.y)
	var center := sz * 0.5
	var sand_r := total * 0.5 * ARENA_FILL            # raio da arena de areia (o resto e arquibancada)
	var side := sand_r * 2.0
	# efeito de impacto: soco de zoom centrado (rapido) + tremor de tela
	if _punch > 0.0:
		var pz: float = 1.0 + 0.045 * _punch * _punch
		sand_r *= pz
		side = sand_r * 2.0
	if _fx.shake > 0.05:
		center += Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * minf(_fx.shake, 14.0) * 0.55
	_px = side / ARENA
	_off = center - Vector2(sand_r, sand_r)
	# areia (poligono ou disco) com aneis de rastelo e marcas
	var apoly := _poly_px(center, sand_r, 1.0)
	var th: Dictionary = THEMES[_theme]
	var tcol: Color = th["col"]
	var torch_c: Color = th["torch"]
	a.draw_colored_polygon(apoly, tcol)
	for k in range(1, 7):
		var fk := float(k) / 7.0
		var ring := _poly_px(center, sand_r, fk)
		ring.append(ring[0])
		a.draw_polyline(ring, Color(0, 0, 0, 0.09), 3.0)
	for k in 160:
		var ang := _hash01(k * 7 + 1) * TAU
		var rad := sqrt(_hash01(k * 13 + 5)) * sand_r * 0.97
		var dp := center + Vector2.from_angle(ang) * rad
		if Geometry2D.is_point_in_polygon(dp, apoly):
			a.draw_circle(dp, 1.0 + _hash01(k) * 1.5, Color(0.2, 0.15, 0.08, 0.25))
	_draw_theme_details(a, apoly, center, sand_r)
	# emblema central
	for rr in [4.2, 3.0, 1.6]:
		a.draw_arc(center, float(rr) * _px, 0.0, TAU, 64, Color(1, 0.9, 0.6, 0.22), 3.0)
	for ang in 8:
		var v := Vector2.from_angle(float(ang) * TAU / 8.0 + PI / 8.0)
		a.draw_line(center + v * 1.6 * _px, center + v * 4.2 * _px, Color(1, 0.9, 0.6, 0.10), 2.0)
	# marcas de inicio
	for sp in _spawns:
		a.draw_arc(_pp(sp), 0.65 * _px, 0.0, TAU, 24, Color(1, 1, 1, 0.14), 2.0)
	# vinheta: escurece as bordas seguindo o formato da arena
	for vk in (3 if SaveGame.light_fx() else 6):
		var vr := _poly_px(center, sand_r, 0.995 - 0.05 * float(vk))
		vr.append(vr[0])
		a.draw_polyline(vr, Color(0, 0, 0, 0.2 - 0.03 * float(vk)), sand_r * 0.07)
	# brilho pulsante na borda da arena + particulas flutuando (cor da tocha do tema)
	var lite: bool = SaveGame.light_fx()
	if not lite:
		var rimp: float = 0.5 + 0.5 * sin(_fx.clock * 1.6)
		var rim := _poly_px(center, sand_r, 0.985)
		rim.append(rim[0])
		a.draw_polyline(rim, Color(torch_c.r, torch_c.g, torch_c.b, 0.14 + 0.12 * rimp), 5.0)
		a.draw_polyline(rim, Color(torch_c.r, torch_c.g, torch_c.b, 0.45 + 0.2 * rimp), 1.5)
	_fx.draw_decals(a, _off, _px, _round)
	_draw_env(a)
	for mk in (0 if lite else 22):
		var mph: float = fposmod(_fx.clock * (0.05 + 0.07 * _hash01(mk * 3 + 1)) + _hash01(mk * 7 + 2), 1.0)
		var ma: float = _hash01(mk * 5 + 4) * TAU
		var mr: float = sqrt(_hash01(mk * 11 + 6)) * sand_r * 0.92
		var mp := center + Vector2.from_angle(ma) * mr + Vector2(sin(_fx.clock * 0.9 + float(mk)) * 6.0, -mph * sand_r * 0.35)
		a.draw_circle(mp, 1.3 + 1.6 * _hash01(mk * 13 + 9), Color(torch_c.r, torch_c.g, torch_c.b, sin(mph * PI) * 0.5))
	# furos
	for o in _pits:
		var pv: Vector3 = o
		var hc := _pp(Vector2(pv.x, pv.y))
		var hr := pv.z * _px
		a.draw_circle(hc, hr * 1.18, Color(0.17, 0.14, 0.1))
		a.draw_circle(hc, hr * 1.06, Color("#5a5163"))
		a.draw_circle(hc, hr, Color("#07060a"))
		a.draw_circle(hc + Vector2(0, hr * 0.1), hr * 0.72, Color("#000000"))
		a.draw_arc(hc, hr, 0.0, TAU, 32, Color("#2d2836"), 2.0)
	_draw_walls(a)
	# pilares
	for oi in _obs.size():
		var ov: Vector3 = _obs[oi]
		var ooff: Vector2 = _obs_off[oi] if oi < _obs_off.size() else Vector2.ZERO
		var pc := _pp(Vector2(ov.x, ov.y) + ooff)
		var pr := ov.z * _px
		var ohp := float(_obs_hp[oi]) if oi < _obs_hp.size() else OBS_HP
		var hurt := 1.0 - clampf(ohp / _obs_hp_max, 0.0, 1.0)
		var oel: String = _obs_el[oi] if oi < _obs_el.size() else "earth"
		var ocol: Color = OBS_COL[oel]
		var is_wall: bool = oi < _obs_grp.size() and int(_obs_grp[oi]) >= 0
		if not is_wall:
			a.draw_circle(pc + Vector2(pr * 0.35, pr * 0.55), pr * 1.05, Color(0, 0, 0, 0.35))
			a.draw_circle(pc, pr, ocol.darkened(0.55))
			a.draw_circle(pc, pr * 0.82, ocol.darkened(0.15))
			a.draw_arc(pc, pr * 1.08, 0.0, TAU, 28, Color(ocol.r, ocol.g, ocol.b, 0.55 + 0.25 * sin(_fx.clock * 3.0 + float(oi))), 2.0)
			a.draw_circle(pc + Vector2(-pr * 0.2, -pr * 0.2), pr * 0.45, Color(1, 1, 1, 0.13))
			a.draw_arc(pc, pr, 0.0, TAU, 28, Color("#2d3140"), 2.0)
		if hurt > 0.0:
			# rachaduras e barrinha de vida do pilar
			var nc := 2 + int(hurt * 5.0)
			for ck in nc:
				var ang := float(ck) * 2.4 + float(oi)
				var p0 := pc + Vector2(cos(ang), sin(ang)) * pr * 0.15
				var p1 := pc + Vector2(cos(ang + 0.35), sin(ang + 0.35)) * pr * (0.55 + 0.4 * hurt)
				a.draw_line(p0, p1, Color(0.08, 0.07, 0.1, 0.9), 2.0)
			a.draw_circle(pc, pr * 0.82, Color(0.8, 0.3, 0.1, hurt * 0.25))
			var bw := pr * 1.6
			var bp := pc + Vector2(-bw * 0.5, -pr - 10.0)
			a.draw_rect(Rect2(bp, Vector2(bw, 5.0)), Color(0, 0, 0, 0.7))
			a.draw_rect(Rect2(bp, Vector2(bw * (1.0 - hurt), 5.0)), Color("#ffb347"))
	if _f.is_empty():
		var msg := "No class loaded.\nUse Admin > Sheet."
		var fnt := PixelStyle.draw_font()
		for ln in msg.split("\n").size():
			var tx: String = msg.split("\n")[ln]
			_say(_off + Vector2(0, side * 0.45 + ln * 26), tx, HORIZONTAL_ALIGNMENT_CENTER, side, 24, Color("#ffd166"), 5, Color(0, 0, 0, 0.9))
		return
	# previa da mira do jogador
	if _state == PLAN and _sel >= 0 and not _spectate and not _blocked(_f[0]):
		_draw_range_ring(a)
	if _state == PLAN and _sel >= 0 and (_drag or _planned) and not _blocked(_f[0]):
		var sh := _shape(0, _sel, _aim)
		_draw_shape(sh, 0.9, false)
		a.draw_circle(_pp(_aim), 4.0, Color(1, 1, 1, 0.6))
		_draw_aim_info(a, sh)
	# habilidades sendo resolvidas
	if _state == RESOLVE:
		var shapes: Array = _res["shapes"]
		for seg in _seq:
			var d: Dictionary = seg["sh"]
			var t0 := float(seg["t0"])
			var t1 := float(seg["t1"])
			if _t < t0:
				continue
			var al := 0.0
			if bool(seg["dash"]):
				al = clampf(1.0 - (_t - t0) / (t1 - t0 + 0.3), 0.0, 1.0) * 0.8
			else:
				al = clampf((_t - t0) / 0.15, 0.0, 1.0)
				if _t > t1:
					al = 0.45
				if _t > _t_dmg:
					al = 0.45 * clampf(1.0 - (_t - _t_dmg) / 0.5, 0.0, 1.0)
			if al > 0.0:
				_draw_shape(d, al, true)
			if not bool(seg["dash"]) and _t >= t0 and str(d["kind"]) != "dash":
				var kfl := clampf((_t - t0) / maxf(0.05, 0.4 * (t1 - t0)), 0.0, 1.0)
				if kfl < 1.0:
					_draw_flight(a, d, kfl)
	# muro da arena: metade de cima na cor da classe adversaria, metade de baixo na do jogador
	var ca: Array = _f[0]["cols"]
	var cb: Array = _f[1]["cols"]
	var wpoly := _poly_px(center, sand_r, (sand_r + 2.0) / sand_r)
	for k in wpoly.size():
		var w0: Vector2 = wpoly[k]
		var w1: Vector2 = wpoly[(k + 1) % wpoly.size()]
		var wc: Color = (cb[2] if (w0.y + w1.y) * 0.5 < center.y else ca[2]) as Color
		a.draw_line(w0, w1, wc, 5.0)
	# tochas no muro: brilho tremulo
	var tstep := maxi(1, wpoly.size() / 8)
	for tk in range(0, wpoly.size(), tstep):
		var tp0: Vector2 = wpoly[tk]
		var od := (tp0 - center).normalized()
		var base := tp0 + od * 4.0
		var fl: float = 0.75 + 0.25 * sin(_fx.clock * 11.0 + float(tk) * 1.9) + 0.1 * sin(_fx.clock * 23.0 + float(tk))
		a.draw_circle(tp0 - od * 26.0, 44.0, Color(torch_c.r, torch_c.g, torch_c.b, 0.045 * fl))
		a.draw_circle(tp0 - od * 12.0, 24.0, Color(torch_c.r, torch_c.g, torch_c.b, 0.07 * fl))
		a.draw_rect(Rect2(base - Vector2(2, 0), Vector2(4, 9)), Color("#3b2a1a"))
		var fh := 7.0 + 3.0 * fl
		a.draw_colored_polygon(PackedVector2Array([base + Vector2(-3.5, 0), base + Vector2(3.5, 0), base + Vector2(0, -fh)]), Color(torch_c.r, torch_c.g, torch_c.b, 0.95))
		a.draw_colored_polygon(PackedVector2Array([base + Vector2(-1.8, 0), base + Vector2(1.8, 0), base + Vector2(0, -fh * 0.6)]), Color(1, 0.95, 0.7, 0.95))
	# herois
	for i in 2:
		var fi: Dictionary = _f[i]
		var cols: Array = fi["cols"]
		var main_c: Color = cols[1]
		var edge_c: Color = cols[0]
		var acc_c: Color = cols[2]
		var p := _pp(_vis[i])
		var r := 0.45 * _px * (1.2 if bool(fi.get("boss", false)) else 1.0)
		if i == 1 and not _spectate and _state != OVER and (fi["st"] as Dictionary).has("Invisible"):
			continue                       # invisivel para o oponente durante o turno inteiro: nada dele aparece (corpo, nome, vida)
		_draw_hero(a, p, r, fi, i)
		_fx.draw_aura(a, p, r, (fi["st"] as Dictionary).keys())
		var nm := str(fi["cname"]) + (" (%s)" % _who(i).to_lower())
		var nm_col: Color = acc_c.lightened(0.35)
		# barra de vida pequena, acima do heroi (segue o heroi)
		var bw := maxf(56.0, r * 2.6)
		var bh := 8.0
		var frac := clampf(float(_hp_shown[i]) / HP_MAX, 0.0, 1.0)
		var bp := p + Vector2(-bw * 0.5, -r - 14.0)
		a.draw_rect(Rect2(bp - Vector2(2, 2), Vector2(bw + 4, bh + 4)), Color(0, 0, 0, 0.85))
		a.draw_rect(Rect2(bp, Vector2(bw, bh)), Color("#3a1d1f"))
		var bcol := Color("#3ecf8e") if i == 0 else Color("#e5484d")
		if frac > 0.0 and frac < 0.25:
			bcol = bcol.lerp(Color("#ff2a2a"), 0.5 + 0.5 * sin(_fx.clock * 9.0))
		var gfrac := clampf(float(_hp_ghost[i]) / HP_MAX, 0.0, 1.0)
		if gfrac > frac:
			a.draw_rect(Rect2(bp + Vector2(bw * frac, 0), Vector2(bw * (gfrac - frac), bh)), Color(1, 1, 1, 0.9))
		a.draw_rect(Rect2(bp, Vector2(bw * frac, bh)), bcol)
		a.draw_rect(Rect2(bp, Vector2(bw * frac, 2.0)), bcol.lightened(0.35))
		if _state != OVER:                  # no resultado, nomes e status somem para nao poluir o texto da vitoria
			_say(p + Vector2(-100, -r - 22), nm, HORIZONTAL_ALIGNMENT_CENTER, 200, 22, nm_col, 5, Color(0, 0, 0, 0.95))
		var st: Dictionary = fi["st"]
		if not st.is_empty() and _state != OVER:
			var stt := ", ".join(st.keys())
			_say(p + Vector2(-110, r + 22), stt, HORIZONTAL_ALIGNMENT_CENTER, 220, 19, Color("#ffd166"), 4, Color(0, 0, 0, 0.95))
	_fx.draw_parts(a, _off, _px)
	# nome da habilidade logo acima de quem a lancou
	if _state == RESOLVE:
		for seg in _seq:
			var d: Dictionary = seg["sh"]
			var t0 := float(seg["t0"])
			var t1 := float(seg["t1"])
			if _t < t0 or _t > t1 + 0.25:
				continue
			var o := int(d["owner"])
			var fade := clampf(1.0 - maxf(0.0, _t - t1) / 0.25, 0.0, 1.0)
			var pop := clampf((_t - t0) / 0.15, 0.0, 1.0)
			var col: Color = (_f[o]["cols"][2] as Color).lightened(0.3)
			col.a = fade
			var tp := _pp(_vis[o]) + Vector2(-100, -0.45 * _px - 34 - pop * 6.0)
			if tp.x < -1.0e8:      # nome da magia sobre o heroi desligado
				_say(tp, str(d["name"]), HORIZONTAL_ALIGNMENT_CENTER, 240, 23, col, 5, Color(0, 0, 0, fade))
	# numeros de dano
	if _state == RESOLVE and _t >= _t_dmg:
		var fl: Array = _res["floaters"]
		for f in fl:
			var fd: Dictionary = f
			var tt := _t - _t_dmg
			var c: Color = fd["col"]
			c.a = clampf(1.0 - tt / 1.0, 0.0, 1.0)
			var pos := _pp(fd["pos"]) + Vector2(-30, -_px * 0.9 - tt * 0.8 * _px)
			var amt := absf(float(str(fd["text"]).to_int()))
			var fs := 22 if amt <= DOT_DMG + 1.0 else clampi(int(28.0 + amt / 10.0), 28, 58)
			if tt < 0.18 and amt > DOT_DMG + 1.0:
				fs = int(float(fs) * (1.0 + 0.6 * (1.0 - tt / 0.18)))      # numero "estoura" ao aparecer
			var oc := Color(0, 0, 0, c.a)
			if amt >= 300.0:
				oc = Color(0.75, 0.45, 0.0, c.a)
			_say(pos - Vector2(0, 0), str(fd["text"]), HORIZONTAL_ALIGNMENT_CENTER, 80, fs, c, 6 if amt >= 300.0 else 5, oc)
	if _state == OVER:
		a.draw_colored_polygon(_poly_px(center, sand_r, 1.0), Color(0.03, 0.02, 0.07, 0.86))      # fundo bem esmaecido
		var rt := _result_text
		var won_r := rt.begins_with("VIC") or "DEFEATED" in rt
		var title := rt
		var subt := ""
		var res_col := Color("#ffd166") if won_r else Color("#ff6b6b")
		if rt.begins_with("VICTORY"):
			title = "VICTORY"
			subt = "You won on points (%s)" % rt.get_slice("(", 1).trim_suffix(")") if "points" in rt else "You defeated %s" % str(_f[1]["cname"])
		elif rt.begins_with("DEFEAT") and not "DEFEATED" in rt:
			title = "DEFEAT"
			subt = "You lost on points (%s)" % rt.get_slice("(", 1).trim_suffix(")") if "points" in rt else "%s beat you" % str(_f[1]["cname"])
		elif rt == "THE GUARDIAN WON":
			title = "DEFEAT"
			subt = "The guardian won. Try again!"
		elif "DEFEATED" in rt:
			subt = "Quest advances!"
		var ts_ := int(clampf(side * 0.8 / (maxf(1.0, float(title.length())) * 0.64), 20.0, 46.0))
		var cy0 := side * 0.5 - float(ts_) * 0.5 - (34.0 if not _spectate and _guard.is_empty() else 12.0)
		_say(_off + Vector2(0, cy0), title, HORIZONTAL_ALIGNMENT_CENTER, side, ts_, res_col, 6, Color(0, 0, 0, 0.9))
		if subt != "":
			_say(_off + Vector2(0, cy0 + float(ts_) + 8.0), subt, HORIZONTAL_ALIGNMENT_CENTER, side, 19, Color("#e4e9f5"), 4, Color(0, 0, 0, 0.9))
		if not _spectate and _guard.is_empty():
			var ty := cy0 + float(ts_) + 58.0
			var cxm := _off.x + side * 0.5
			if _token_won:
				# moeda + "+1 token" centralizados juntos (largura medida com a fonte)
				var tfnt := PixelStyle.draw_font()
				var tok_txt := Lang.tx("+%d token" % _token_n)
				var tw := tfnt.get_string_size(tok_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
				var x0 := cxm - (36.0 + tw) * 0.5
				var tc2 := Vector2(x0 + 16.0, _off.y + ty - 2.0)
				a.draw_circle(tc2, 17.0, Color(0.45, 0.30, 0.08))
				a.draw_circle(tc2, 15.0, Color(0.96, 0.76, 0.22))
				a.draw_arc(tc2, 11.0, 0, TAU, 20, Color(0.70, 0.48, 0.10), 1.5)
				var gem2 := PackedVector2Array([tc2 + Vector2(0, -8), tc2 + Vector2(7, 0), tc2 + Vector2(0, 8), tc2 + Vector2(-7, 0)])
				a.draw_colored_polygon(gem2, Color(0.62, 0.34, 0.95))
				a.draw_polyline(gem2 + PackedVector2Array([gem2[0]]), Color(0.95, 0.85, 1.0), 1.5)
				_say(Vector2(x0 + 38.0, _off.y + ty), "+%d token" % _token_n, HORIZONTAL_ALIGNMENT_LEFT, tw + 8.0, 28, Color("#ffd166"), 5, Color(0, 0, 0, 0.9))
			else:
				_say(_off + Vector2(0, ty), "No token this time", HORIZONTAL_ALIGNMENT_CENTER, side, 19, Color("#aa9fc8"), 4, Color(0, 0, 0, 0.9))
	# relogio circular da rodada (canto superior direito)
	if _state == PLAN and not _spectate and _started and not _locked():
		var tc := _off + Vector2(side - 38.0, 40.0)
		var frac_t := clampf(_plan_t / PLAN_TIME, 0.0, 1.0)
		var tmr_col := Color("#3ecf8e").lerp(Color("#ffd166"), clampf(1.0 - frac_t * 2.0, 0.0, 1.0)).lerp(Color("#ff4d4d"), clampf(1.0 - frac_t * 3.0, 0.0, 1.0))
		a.draw_circle(tc, 27.0, Color(0, 0, 0, 0.6))
		a.draw_arc(tc, 22.0, 0.0, TAU, 40, Color(1, 1, 1, 0.15), 6.0)
		a.draw_arc(tc, 22.0, -PI * 0.5, -PI * 0.5 + TAU * frac_t, 40, tmr_col, 6.0)
		_say(tc + Vector2(-20, -13), str(ceili(_plan_t)), HORIZONTAL_ALIGNMENT_CENTER, 40, 26, tmr_col.lightened(0.25), 4, Color(0, 0, 0, 0.9))
	if _state == OVER:
		pass
	elif _state == PLAN and not _spectate and _sel < 0 and not _blocked(_f[0]) and _intro_t <= 0.0:
		var ult_rdy := _round >= ULT_ROUND and float(_f[0].get("ult", 0.0)) >= ULT_NEED
		var hint := "Press PVP vs AI when ready"
		var hcol := Color(1, 1, 1, 0.9)
		if ult_rdy and not _wait_start:
			hint = "ULTIMATE READY"
			hcol = Color("#ffd166").lerp(Color.WHITE, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008))
		var show_drag := _round <= 1                       # a instrucao so aparece na primeira rodada
		var hy := side * 0.5 - 12.0
		if not show_drag and not _wait_start and not ult_rdy:
			hy = -9999.0
		# fundo escuro atras do texto (leitura nitida sobre o campo)
		var two_top := hy - 14.0 - 28.0 if (_wait_start or ult_rdy) else hy - 14.0
		var bg_h := (hy + 22.0 + 14.0) - two_top if not (_wait_start or ult_rdy) else (hy + 14.0 + 22.0 + 14.0) - two_top
		if not show_drag and (_wait_start or ult_rdy):
			bg_h -= 36.0
		var bg_sb := StyleBoxFlat.new()
		bg_sb.bg_color = Color(0.04, 0.03, 0.10, 0.78)
		bg_sb.set_corner_radius_all(14)
		bg_sb.set_border_width_all(2)
		bg_sb.border_color = Color(1, 0.82, 0.4, 0.45)
		if hy > -9000.0:
			a.draw_style_box(bg_sb, Rect2(_off + Vector2(side * 0.06, two_top), Vector2(side * 0.88, bg_h)))
		if _wait_start or ult_rdy:
			_say(_off + Vector2(0, hy - 14.0), hint, HORIZONTAL_ALIGNMENT_CENTER, side, 22, hcol, 4, Color(0, 0, 0, 0.9))   # no meio do campo: nao cobre os nomes
			hy += 14.0
		# instrucao: como jogar a rodada
		if show_drag:
			_say(_off + Vector2(0, hy + 8.0), "Drag a skill onto the field to use it", HORIZONTAL_ALIGNMENT_CENTER, side, 20, Color(1, 1, 1, 0.85), 4, Color(0, 0, 0, 0.9))
	# (o log com os nomes das magias nao e mais desenhado na arena)
	_draw_timeline(a, sz, center)
	_draw_intro(a, sz, center, side)
	if _scr_flash > 0.0:
		a.draw_rect(Rect2(Vector2.ZERO, sz), Color(1, 1, 1, clampf(_scr_flash, 0.0, 1.0) * 0.7))

## Anel tracejado com o alcance maximo da habilidade escolhida (a partir do heroi).
func _draw_range_ring(a: CanvasItem) -> void:
	var fi: Dictionary = _f[0]
	var rng := _srange(fi, _sel)
	if _stype(fi, _sel) == "DASH":
		rng *= float(fi["dash_mult"]) * _dash_at(fi["pos"])
	var c := _pp(fi["pos"])
	var rad := rng * _px
	var col: Color = (fi["cols"][2] as Color).lightened(0.2)
	col.a = 0.45
	var n := 36
	for k in n:
		var a0 := TAU * float(k) / float(n)
		a.draw_arc(c, rad, a0, a0 + TAU / float(n) * 0.55, 6, col, 2.0)

## Etiqueta junto a mira: nome, dano estimado e se o adversario esta dentro da area agora.
func _draw_aim_info(a: CanvasItem, sh: Dictionary) -> void:
	var fi: Dictionary = _f[0]
	var t := _stype(fi, _sel)
	var ep: Vector2 = _f[1]["pos"]
	var inside := false
	match str(sh["kind"]):
		"circle", "ult":
			inside = _hit_point(sh, ep, 0.4)
		"line":
			var cp := Geometry2D.get_closest_point_to_segment(ep, sh["a"], sh["b"])
			inside = cp.distance_to(ep) <= 0.8
	var txt := ""                    # sem o nome da magia: so o dano e se acerta
	if t != "DASH":
		txt = "-%d" % int(_est_dmg(0, _sel))
	var col := Color("#ffd166")
	if t != "DASH":
		txt += ("  HIT!" if inside else "  no target now")
		col = Color("#3ecf8e") if inside else Color(1, 1, 1, 0.75)
	var pa := _pp(_aim)
	var y := clampf(pa.y - 0.9 * _px, 18.0, _arena.size.y - 60.0)
	var x := clampf(pa.x - 130.0, 0.0, _arena.size.x - 260.0)
	if txt != "":
		_say(Vector2(x, y), txt, HORIZONTAL_ALIGNMENT_CENTER, 260, 17, col, 4, Color(0, 0, 0, 0.95))
	var epx := _pp(ep)
	if inside and t != "DASH":
		a.draw_arc(epx, 0.62 * _px, 0.0, TAU, 28, Color("#3ecf8e"), 3.0)


## Marcadores da ordem das acoes da rodada (verde = voce, vermelho = adversario).
func _draw_timeline(a: CanvasItem, sz: Vector2, center: Vector2) -> void:
	if _state != RESOLVE or _seq.is_empty():
		return
	var n := _seq.size() + 1
	var cw := 24.0
	var gap := 6.0
	var x0 := center.x - (float(n) * cw + float(n - 1) * gap) * 0.5
	var y0 := 3.0
	for k in n:
		var r := Rect2(Vector2(x0 + float(k) * (cw + gap), y0), Vector2(cw, cw))
		var col := Color("#ffd166")
		var cur := false
		var done := false
		var dash := false
		if k < _seq.size():
			var sg: Dictionary = _seq[k]
			var d: Dictionary = sg["sh"]
			col = Color("#3ecf8e") if int(d["owner"]) == 0 else Color("#e5484d")
			cur = _t >= float(sg["t0"]) and _t <= float(sg["t1"])
			done = _t > float(sg["t1"])
			dash = bool(sg["dash"])
		else:
			cur = _t >= _t_dmg
		var al := 0.4 if done else 1.0
		a.draw_rect(r, Color(0, 0, 0, 0.8))
		a.draw_rect(r, Color(col.r, col.g, col.b, al), false, 3.0 if cur else 2.0)
		var c := r.get_center()
		var ic := Color(col.r, col.g, col.b, al)
		if k >= _seq.size():
			a.draw_line(c + Vector2(-6, -6), c + Vector2(6, 6), ic, 3.0)
			a.draw_line(c + Vector2(-6, 6), c + Vector2(6, -6), ic, 3.0)
		elif dash:
			a.draw_polyline(PackedVector2Array([c + Vector2(-5, -6), c + Vector2(2, 0), c + Vector2(-5, 6)]), ic, 3.0)
			a.draw_polyline(PackedVector2Array([c + Vector2(1, -6), c + Vector2(8, 0), c + Vector2(1, 6)]), ic, 3.0)
		else:
			a.draw_circle(c, 6.0, ic)
		if cur:
			a.draw_rect(r.grow(2.0), Color(1, 1, 1, 0.9), false, 1.0)

## Entrada dramatica do guardiao: faixa com o nome deslizando pela arena.
func _draw_intro(a: CanvasItem, sz: Vector2, center: Vector2, side: float) -> void:
	if _intro_t <= 0.0 or _guard.is_empty() or _f.size() < 2:
		return
	var k := clampf(1.0 - _intro_t / INTRO_TOTAL, 0.0, 1.0)
	var al := clampf(minf(k / 0.12, (1.0 - k) / 0.2), 0.0, 1.0)
	var slide := clampf(k / 0.22, 0.0, 1.0)
	slide = 1.0 - (1.0 - slide) * (1.0 - slide)
	var pal: Array = _f[1]["cols"]
	var acc: Color = pal[2]
	var mainc: Color = pal[1]
	a.draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, 0.62 * al))
	var bh := side * 0.26
	var x := lerpf(-sz.x, 0.0, slide)
	var y := center.y - bh * 0.5
	a.draw_rect(Rect2(Vector2(x, y), Vector2(sz.x, bh)), Color(mainc.r, mainc.g, mainc.b, 0.0).lerp(mainc.darkened(0.6), 0.95 * al))
	a.draw_rect(Rect2(Vector2(x, y), Vector2(sz.x, 4)), Color(acc.r, acc.g, acc.b, al))
	a.draw_rect(Rect2(Vector2(x, y + bh - 4), Vector2(sz.x, 4)), Color(acc.r, acc.g, acc.b, al))
	var title := "FUSION GUARDIAN" if str(_guard.get("kind", "")) == "fusion" else "GUARDIAN"
	var nm := str(_guard["name"])
	var fs := int(clampf(sz.x * 0.94 / (maxf(1.0, float(nm.length())) * 0.64), 16.0, 32.0))
	_say(Vector2(x, y + bh * 0.14), title, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 20, Color(1.0, 0.82, 0.4, al), 5, Color(0, 0, 0, al))
	_say(Vector2(x, y + bh * 0.5), nm, HORIZONTAL_ALIGNMENT_CENTER, sz.x, fs, Color(1, 1, 1, al), 6, Color(0, 0, 0, al))

## Detalhes do piso de cada tema (clipados pelo poligono da arena).
func _draw_theme_details(a: CanvasItem, apoly: PackedVector2Array, center: Vector2, sand_r: float) -> void:
	var t: float = _fx.clock
	match _theme:
		"lava":
			for k in 16:
				var an := _hash01(k * 5 + 3) * TAU
				var pts := PackedVector2Array()
				var cur := center + Vector2.from_angle(an) * sand_r * 0.12
				for sgm in 6:
					cur += Vector2.from_angle(an + (_hash01(k * 31 + sgm) - 0.5) * 1.1) * sand_r * 0.17
					pts.append(cur)
				pts.insert(0, center + Vector2.from_angle(an) * sand_r * 0.12)
				var pulse := 0.5 + 0.5 * sin(t * 2.0 + float(k))
				_draw_clipped(a, pts, apoly, Color(1.0, 0.45, 0.1, 0.25 + 0.3 * pulse), 3.0)
				_draw_clipped(a, pts, apoly, Color(1.0, 0.85, 0.3, 0.2 * pulse), 1.0)
		"ice":
			for k in 9:
				var p0 := center + Vector2.from_angle(_hash01(k * 11 + 1) * TAU) * sand_r * 1.1
				var p1 := center - (p0 - center) * (0.4 + 0.5 * _hash01(k * 17))
				_draw_clipped(a, PackedVector2Array([p0, p1]), apoly, Color(1, 1, 1, 0.22), 2.0)
			for k in 14:
				var sp := center + Vector2.from_angle(_hash01(k * 3 + 9) * TAU) * sqrt(_hash01(k * 7 + 2)) * sand_r * 0.9
				var tw := 0.5 + 0.5 * sin(t * 3.0 + float(k) * 1.7)
				if Geometry2D.is_point_in_polygon(sp, apoly):
					a.draw_line(sp - Vector2(3, 0), sp + Vector2(3, 0), Color(1, 1, 1, 0.5 * tw), 1.0)
					a.draw_line(sp - Vector2(0, 3), sp + Vector2(0, 3), Color(1, 1, 1, 0.5 * tw), 1.0)
		"stone":
			var step := sand_r * 0.34
			for k in range(-4, 5):
				var o := float(k) * step
				_draw_clipped(a, PackedVector2Array([center + Vector2(o, -sand_r * 1.2), center + Vector2(o, sand_r * 1.2)]), apoly, Color(0, 0, 0, 0.2), 2.0)
				_draw_clipped(a, PackedVector2Array([center + Vector2(-sand_r * 1.2, o), center + Vector2(sand_r * 1.2, o)]), apoly, Color(0, 0, 0, 0.2), 2.0)
		"sky":
			for k in 7:
				var cp := center + Vector2(fposmod(_hash01(k * 9 + 4) * sand_r * 2.4 + t * 6.0 * (0.5 + _hash01(k)), sand_r * 2.4) - sand_r * 1.2, (_hash01(k * 13 + 8) - 0.5) * sand_r * 1.7)
				if Geometry2D.is_point_in_polygon(cp, apoly):
					for q in 3:
						a.draw_circle(cp + Vector2(float(q) * 12.0 - 12.0, 0), 14.0 - absf(float(q) - 1.0) * 4.0, Color(1, 1, 1, 0.1))

## Efeito especial do cenario: marca da erupcao (lava) e riscos do vento (ar).
func _draw_env(a: CanvasItem) -> void:
	var clk: float = _fx.clock
	# zonas de chao da skill 3 e clones esperando a proxima rodada
	for zz in _zones:
		var zd: Dictionary = zz
		var zc := _pp(zd["c"])
		var zr := float(zd["r"]) * _px
		var zcol: Color = zd["col"]
		var zp := 0.5 + 0.5 * sin(clk * 5.0)
		a.draw_circle(zc, zr, Color(zcol.r, zcol.g, zcol.b, 0.16 + 0.1 * zp))
		a.draw_arc(zc, zr, 0.0, TAU, 36, Color(zcol.r, zcol.g, zcol.b, 0.9), 2.5)
		for zk in 4:
			var zph := fposmod(clk * 0.7 + float(zk) * 0.25, 1.0)
			a.draw_circle(zc + Vector2.from_angle(float(zk) * 1.7 + clk) * zr * 0.55 * (1.0 - zph * 0.3) + Vector2(0, -zph * zr * 0.5), maxf(1.5, zr * 0.06), Color(zcol.r, zcol.g, zcol.b, 0.8 * (1.0 - zph)))
	for ai2 in _f.size():                   # aura ativa: anel pulsante em volta do dono
		var fa2: Dictionary = _f[ai2]
		if int(fa2.get("aura", 0)) > 0 or float(fa2.get("aura_vis", 0.0)) > 0.0:
			var acol: Color = (fa2["cols"][2] as Color)
			var apc := _pp(_vis[ai2])
			var apr := AURA_R * _px
			var apu := 0.5 + 0.5 * sin(clk * 4.0)
			a.draw_circle(apc, apr, Color(acol.r, acol.g, acol.b, 0.10 + 0.07 * apu))
			a.draw_arc(apc, apr, 0.0, TAU, 40, Color(acol.r, acol.g, acol.b, 0.85), 2.5)
			a.draw_arc(apc, apr * (0.55 + 0.45 * fposmod(clk * 0.8, 1.0)), 0.0, TAU, 32, Color(acol.r, acol.g, acol.b, 0.5 * (1.0 - fposmod(clk * 0.8, 1.0))), 2.0)
	for ci in _f.size():
		if (_f[ci] as Dictionary).has("clone") and _state != RESOLVE:
			var cc2: Color = (_f[ci]["cols"] as Array)[2]
			var cpx := _pp(_f[ci]["clone"])
			var cr: float = 0.45 * _px
			var cpul: float = 0.5 + 0.5 * sin(_fx.clock * 5.0)
			a.draw_circle(cpx, cr * 1.5, Color(cc2.r, cc2.g, cc2.b, 0.14 + 0.08 * cpul))
			a.draw_arc(cpx, cr * 1.5, 0.0, TAU, 28, Color(cc2.r, cc2.g, cc2.b, 0.85), 2.5)
			var cdir: Vector2 = _pp(_vis[1 - ci]) - cpx
			var cfx: bool = absf(cdir.x) > absf(cdir.y)
			var cpxs: float = maxf(2.0, roundf(cr * 2.2 / float(HeroSprite.H)))
			var cfeet := Vector2(roundf(cpx.x), roundf(cpx.y + float(HeroSprite.H) * cpxs * 0.5))
			HeroSprite.draw(a, cfeet, cpxs, _f[ci]["cols"], 2 if cfx else (0 if cdir.y > 0.0 else 1), int(_fx.clock * 8.0) % 4, cfx and cdir.x < 0.0, false, 0.0, 0.4 + 0.15 * cpul, "Fire", false, (_f[ci] as Dictionary).get("armor", {}), str(_f[ci].get("race", "")) if str(_f[ci].get("race", "")) != "" else "none")
			_say(cpx + Vector2(0, -cr * 2.6), "CLONE", HORIZONTAL_ALIGNMENT_CENTER, 90.0, 14, Color(cc2.r, cc2.g, cc2.b, 1.0), 3, Color(0, 0, 0, 0.85))
	if _env() == "fire" and _geyser != Vector2.INF:
		var gc := _pp(_geyser)
		var gr := GEYSER_R * _px
		var pul := 0.5 + 0.5 * sin(clk * 6.0)
		a.draw_circle(gc, gr, Color(1.0, 0.35, 0.1, 0.16 + 0.12 * pul))
		a.draw_arc(gc, gr, 0.0, TAU, 36, Color(1.0, 0.55, 0.15, 0.85), 2.5)
		a.draw_arc(gc, gr * (0.35 + 0.45 * pul), 0.0, TAU, 28, Color(1.0, 0.85, 0.3, 0.8), 2.0)
		for k in 5:
			var ph := fposmod(clk * 0.9 + float(k) * 0.2, 1.0)
			a.draw_circle(gc + Vector2((float(k) - 2.0) * gr * 0.3, -ph * gr * 0.9), maxf(1.5, gr * 0.06), Color(1.0, 0.7, 0.2, 0.8 * (1.0 - ph)))
	elif _env() == "earth" and _quake_c != Vector2.INF:
		# muro de tremor: faixa marcada no chao com rachaduras; no fim da rodada o chao treme e pedras sobem
		var qn := _quake_d.orthogonal()
		var qpul := 0.5 + 0.5 * sin(clk * 5.0)
		var qquad := PackedVector2Array([_pp(_quake_c - _quake_d * QUAKE_LEN - qn * QUAKE_HALF), _pp(_quake_c + _quake_d * QUAKE_LEN - qn * QUAKE_HALF), _pp(_quake_c + _quake_d * QUAKE_LEN + qn * QUAKE_HALF), _pp(_quake_c - _quake_d * QUAKE_LEN + qn * QUAKE_HALF)])
		a.draw_colored_polygon(qquad, Color(0.55, 0.38, 0.2, 0.28 + 0.14 * qpul))
		var qedge := qquad.duplicate()
		qedge.append(qquad[0])
		a.draw_polyline(qedge, Color(0.85, 0.6, 0.3, 0.55 + 0.35 * qpul), 2.5)
		var zig := PackedVector2Array()
		for zk in 9:
			var zt := lerpf(-QUAKE_LEN, QUAKE_LEN, float(zk) / 8.0)
			zig.append(_pp(_quake_c + _quake_d * zt + qn * (0.22 if zk % 2 == 0 else -0.22)))
		a.draw_polyline(zig, Color(0.2, 0.12, 0.06, 0.8), 2.0)
		for dk in 5:
			var dph := fposmod(clk * 0.8 + float(dk) * 0.2, 1.0)
			var dpos := _quake_c + _quake_d * lerpf(-QUAKE_LEN, QUAKE_LEN, _hash01(dk * 3 + 1)) + qn * (_hash01(dk * 7 + 2) - 0.5) * QUAKE_HALF
			a.draw_circle(_pp(dpos) + Vector2(0.0, -dph * _px * 0.4), maxf(1.5, _px * 0.05), Color(0.9, 0.8, 0.6, 0.7 * (1.0 - dph)))
	elif _env() == "air" and _wind != Vector2.ZERO:
		var wd := _wind.normalized()
		for k in 9:
			var base := Vector2(5, 5) + wd.orthogonal() * (float(k) - 4.0) * 1.05 + wd * (fposmod(clk * 1.8 + float(k) * 0.43, 8.0) - 4.0)
			if _edge_margin(base) > 0.3 and _edge_margin(base + wd * 0.9) > 0.3:
				a.draw_line(_pp(base), _pp(base + wd * 0.9), Color(1, 1, 1, 0.25), 2.0)
		var ac := _pp(Vector2(1.3, 1.1))
		var tip := ac + wd * _px * 0.7
		a.draw_line(ac - wd * _px * 0.7, tip, Color(1, 1, 1, 0.7), 3.0)
		a.draw_line(tip, tip - wd.rotated(0.5) * _px * 0.35, Color(1, 1, 1, 0.7), 3.0)
		a.draw_line(tip, tip - wd.rotated(-0.5) * _px * 0.35, Color(1, 1, 1, 0.7), 3.0)

func _draw_clipped(a: CanvasItem, pts: PackedVector2Array, poly: PackedVector2Array, col: Color, w: float) -> void:
	for seg in Geometry2D.clip_polyline_with_polygon(pts, poly):
		var sp: PackedVector2Array = seg
		if sp.size() >= 2:
			a.draw_polyline(sp, col, w)

## Heroi: o mesmo boneco pixelado da quest, visto de cima (frente / costas / lado conforme o inimigo).
func _draw_hero(a: CanvasItem, p: Vector2, r0: float, fi: Dictionary, i: int) -> void:
	var cols: Array = fi["cols"]
	var acc_c: Color = cols[2]
	var clk: float = _fx.clock
	var dir := _pp(_vis[1 - i]) - p
	dir = dir.normalized() if dir.length() > 1.0 else Vector2(0, 1)
	var px: float = maxf(2.0, roundf(r0 * 2.2 / float(HeroSprite.H)))
	# andando? (passos animados so enquanto a posicao muda)
	if p.distance_to(_hlast[i]) > 0.3:
		_hmv[i] = clk + 0.15
	_hlast[i] = p
	var walking: bool = clk < float(_hmv[i])
	var step: int = int(clk * 8.0) % 4
	var face := 0
	var flip := false
	if absf(dir.x) > absf(dir.y):
		face = 2
		flip = dir.x < 0.0
	else:
		face = 0 if dir.y > 0.0 else 1
	var bob: float = roundf(absf(sin(clk * 3.2 + float(i) * 1.7)) * px * 0.6)
	var feet := Vector2(roundf(p.x), roundf(p.y + float(HeroSprite.H) * px * 0.5))
	# sombra eliptica no chao
	var sh := PackedVector2Array()
	for k in 20:
		var an := TAU * float(k) / 20.0
		sh.append(feet + Vector2(0, -px * 0.5) + Vector2(cos(an) * px * 5.6, sin(an) * px * 2.0))
	a.draw_colored_polygon(sh, Color(0, 0, 0, 0.38))
	# poca de luz da cor da classe no chao + anel da raca
	var lp: float = 0.5 + 0.5 * sin(clk * 2.4 + float(i))
	var lc := feet + Vector2(0, -px * 0.5)
	for lk in (0 if SaveGame.light_fx() else 5):
		a.draw_circle(lc, px * (8.5 - 1.3 * float(lk)) * (1.0 + 0.05 * lp), Color(acc_c.r, acc_c.g, acc_c.b, 0.05 + 0.025 * float(lk)))
	var rid: String = str(fi.get("race", ""))
	if rid != "" and RaceData.DATA.has(rid):
		var rcol := Color(str(RaceData.DATA[rid]["color"]))
		a.draw_arc(lc, px * 6.4, 0.0, TAU, 28, Color(rcol.r, rcol.g, rcol.b, 0.55 + 0.25 * lp), 2.0)
		for rk in 3:
			var ra2: float = clk * 1.2 + float(rk) * TAU / 3.0
			a.draw_circle(lc + Vector2.from_angle(ra2) * px * 6.4, maxf(1.5, px * 0.35), Color(rcol.r, rcol.g, rcol.b, 0.9))
	if bool(fi.get("boss", false)):
		for k in 2:
			a.draw_arc(p, r0 * (1.4 + 0.12 * float(k) + 0.05 * sin(clk * 4.0 + float(k))), 0.0, TAU, 36, Color(acc_c.r, acc_c.g, acc_c.b, 0.55 - 0.22 * float(k)), 2.5)
	if i == 0 and not _spectate and Idle.blessed():      # aura ao vivo: some quando a bencao acaba, mesmo no meio da luta
		for k in 3:
			a.draw_arc(p, r0 * (1.25 + 0.14 * float(k) + 0.06 * sin(clk * 3.0 + float(k))), 0.0, TAU, 36, Color(1.0, 0.85, 0.35, 0.5 - 0.14 * float(k)), 2.5)
		a.draw_circle(p, r0 * 1.2, Color(1.0, 0.85, 0.4, 0.10 + 0.05 * sin(clk * 4.0)))
		for k in 6:
			var sa := clk * 1.6 + float(k) * TAU / 6.0
			var sp0 := p + Vector2(cos(sa), sin(sa)) * r0 * 1.35
			a.draw_circle(sp0, maxf(1.5, r0 * 0.07), Color(1.0, 0.95, 0.6, 0.85))
		for k in 4:
			var ph := fposmod(clk * 0.8 + float(k) * 0.25, 1.0)
			a.draw_circle(p + Vector2((float(k) - 1.5) * r0 * 0.4, -ph * r0 * 1.8), maxf(1.2, r0 * 0.05), Color(1.0, 0.92, 0.5, 0.8 * (1.0 - ph)))
	var white: float = clampf(float(_fx.flash[i]) / 0.22, 0.0, 1.0) * 0.8
	# elemento dominante define o cabelo/capacete do avatar
	var fr: Dictionary = fi["fr"]
	var best := "Fire"
	var bv := -1.0
	for k in ["Fire", "Water", "Earth", "Air"]:
		if float(fr.get(k, 0.0)) > bv:
			bv = float(fr.get(k, 0.0))
			best = k
	# pose de conjuracao enquanto a magia dele esta acontecendo
	var casting := false
	if _state == RESOLVE:
		for sg in _seq:
			var sgd: Dictionary = sg
			if not bool(sgd["dash"]) and int((sgd["sh"] as Dictionary)["owner"]) == i and _t >= float(sgd["t0"]) - 0.1 and _t <= float(sgd["t1"]) + 0.2:
				casting = true
	var hst: Dictionary = fi["st"]
	var inv_a := 1.0
	if hst.has("Invisible"):
		inv_a = 0.45 if i == 0 else 0.22
	if hst.has("Shield"):
		a.draw_arc(p, r0 * 1.5, 0.0, TAU, 32, Color(0.45, 0.8, 1.0, 0.85), 3.0)
		a.draw_circle(p, r0 * 1.5, Color(0.45, 0.8, 1.0, 0.12))
	if hst.has("Reflect"):
		a.draw_arc(p, r0 * 1.7, 0.0, TAU, 32, Color(1.0, 0.7, 0.3, 0.85), 3.0)
	var hrace: String = str(fi.get("race", ""))
	HeroSprite.draw(a, feet - Vector2(0, bob), px, cols, face, step, flip, walking, white, inv_a, best, casting, fi.get("armor", {}), hrace if hrace != "" else "none")
	if casting:
		var hpos := HeroSprite.hand(feet - Vector2(0, bob), px, face, flip)
		a.draw_circle(hpos, px * 3.5, Color(acc_c.r, acc_c.g, acc_c.b, 0.3))
		a.draw_circle(hpos, px * 1.6, Color(1, 1, 1, 0.7))


## Arquibancada do coliseu: desenhada uma vez por luta (fica atras do campo).
func _on_stands_draw() -> void:
	var s := _stands
	var sz := s.size
	s.draw_rect(Rect2(Vector2.ZERO, sz), Color("#14111b"))
	var total := minf(sz.x, sz.y)
	var center := sz * 0.5
	var sand_r := total * 0.5 * ARENA_FILL
	var ca: Array = [Color("#7f1d1d"), Color("#e5392b"), Color("#ff8a80")]
	var cb: Array = [Color("#1d3a7f"), Color("#2b6be5"), Color("#80b0ff")]
	if not _f.is_empty():
		ca = _f[0]["cols"]
		cb = _f[1]["cols"]
	var half := total * 0.5
	# degraus de torcida em fileiras que seguem o formato da arena
	var r := sand_r + 10.0
	var rmax := half * 1.42 + 6.0
	var row := 0
	while r < rmax:
		var f := r / sand_r
		var rp := _poly_px(center, sand_r, f)
		var pts := _perimeter(rp, 12.0, 5.5 if row % 2 == 1 else 0.0)
		for k in pts.size():
			var pos: Vector2 = pts[k]
			if absf(pos.x - center.x) > half or absf(pos.y - center.y) > half:
				continue
			var upper := pos.y < center.y
			var cols: Array = cb if upper else ca
			var idx := int(_hash01(row * 701 + k) * 3.0) % 3
			var col: Color = (cols[idx] as Color).darkened(0.25 + 0.05 * float(row % 4)).lerp(Color("#14111b"), 0.62)   # torcida discreta
			s.draw_rect(Rect2(pos - Vector2(2, 2), Vector2(4, 4)), col)
		if row % 3 == 2:
			var sp := _poly_px(center, sand_r, (r + 6.0) / sand_r)
			sp.append(sp[0])
			s.draw_polyline(sp, Color(0, 0, 0, 0.35), 3.0)
		r += 12.0
		row += 1
	# muro de pedra com arcos (fachada do coliseu)
	var wr := sand_r + 6.0
	var wall := _poly_px(center, sand_r, wr / sand_r)
	var wl := wall.duplicate()
	wl.append(wall[0])
	s.draw_polyline(wl, Color("#3b3647"), 14.0)
	var outer := _poly_px(center, sand_r, (wr + 7.0) / sand_r)
	outer.append(outer[0])
	s.draw_polyline(outer, Color("#575166"), 2.0)
	for p in _perimeter(wall, 22.0, 0.0):
		s.draw_circle(p, 4.5, Color("#0d0b12"))
	# portoes norte e sul, com a cor de cada classe
	for g in 2:
		var dir := Vector2(0, -1) if g == 0 else Vector2(0, 1)
		var gcol: Color = (cb[2] if g == 0 else ca[2]) as Color
		var hit = null
		for k in wall.size():
			var h = Geometry2D.segment_intersects_segment(center, center + dir * 2000.0, wall[k], wall[(k + 1) % wall.size()])
			if h != null:
				hit = h
				break
		if hit != null:
			var gp: Vector2 = hit
			s.draw_rect(Rect2(gp - Vector2(26, 8), Vector2(52, 16)), Color("#050408"))
			s.draw_line(gp + Vector2(-27, -9), gp + Vector2(27, -9), gcol, 3.0)
			s.draw_line(gp + Vector2(-27, 9), gp + Vector2(27, 9), gcol, 3.0)
	# tochas em volta do muro
	var tw := _poly_px(center, sand_r, (wr + 10.0) / sand_r)
	var tpts := _perimeter(tw, 1.0, 0.0)
	for k in 8:
		if tpts.is_empty():
			break
		var tp: Vector2 = tpts[int((float(k) + 0.5) / 8.0 * float(tpts.size())) % tpts.size()]
		if absf(tp.x - center.x) < 22.0:
			continue
		var tc: Color = (cb[1] if tp.y < center.y else ca[1]) as Color
		s.draw_circle(tp, 11.0, Color(tc.r, tc.g, tc.b, 0.10))
		s.draw_circle(tp, 7.0, Color("#2a2330"))
		s.draw_circle(tp + Vector2(0, -3), 5.0, tc.lightened(0.25))
		s.draw_circle(tp + Vector2(0, -4), 2.5, Color("#fff1a8"))

func _draw_shape(sh: Dictionary, alpha: float, hit_flash: bool) -> void:
	var a := _arena
	var o := int(sh["owner"])
	var pal: Array = _f[o]["cols"]
	var edge_c: Color = pal[0]
	var main_c: Color = pal[1]
	var acc_c: Color = pal[2]
	# a cor do feitico e a paleta de quem lancou (e nao mais a cor do tipo)
	var c := acc_c
	c.a = alpha
	var fill := main_c
	fill.a = alpha * 0.34
	var inner := edge_c.lightened(0.15)
	inner.a = alpha * 0.9
	var pa := _pp(sh["a"])
	var pb := _pp(sh["b"])
	var org_u: Vector2 = (_res["s"][o] if (_state == RESOLVE and not _res.is_empty()) else _f[o]["pos"])
	if sh.has("org"):
		org_u = sh["org"]                                        # sombra do clone: origem no clone
	var po := _pp(org_u)
	# aura no lancador: anel que pulsa enquanto o feitico existe
	var pulse := 0.62 + 0.18 * sin(Time.get_ticks_msec() * 0.012)
	a.draw_arc(po, pulse * _px, 0.0, TAU, 28, c, 4.0)
	a.draw_arc(po, (pulse + 0.18) * _px, 0.0, TAU, 28, Color(main_c.r, main_c.g, main_c.b, alpha * 0.6), 2.0)
	var tag_pos := pb
	match str(sh["kind"]):
		"dash":
			# rastro com imagens residuais do lancador
			var dpx := PackedVector2Array()
			for dp0 in sh.get("pts", [sh["a"], sh["b"]]):
				dpx.append(_pp(dp0))
			if dpx.size() < 2:
				dpx = PackedVector2Array([pa, pb])
			a.draw_polyline(dpx, Color(main_c.r, main_c.g, main_c.b, alpha * 0.55), 0.5 * _px)
			a.draw_polyline(dpx, c, 3.0)
			for bk in range(1, dpx.size() - 1):                      # marca os pontos de ricochete
				a.draw_circle(dpx[bk], 0.14 * _px, c)
			for k in range(1, 4):
				var gp := _pp(_path_at(sh.get("pts", [sh["a"], sh["b"]]), float(k) / 4.0))
				a.draw_circle(gp, 0.34 * _px, Color(main_c.r, main_c.g, main_c.b, alpha * (0.15 + 0.08 * float(k))))
				a.draw_arc(gp, 0.34 * _px, 0.0, TAU, 16, c, 1.5)
			a.draw_circle(pb, 0.3 * _px, fill)
			a.draw_arc(pb, 0.3 * _px, 0.0, TAU, 20, c, 2.0)
			tag_pos = Vector2.INF
		"line":
			a.draw_line(pa, pb, fill, 0.8 * _px)
			a.draw_line(pa, pb, inner, 0.28 * _px)
			a.draw_line(pa, pb, c, 2.0)
			a.draw_circle(pa, 0.22 * _px, c)            # boca do disparo, colada no lancador
			a.draw_circle(pb, 0.2 * _px, c)
		"ult":
			var edge := c
			if hit_flash and sh.get("hit", false) and _t >= _t_dmg:
				edge = Color(1, 1, 1, alpha)
			match str(sh["u"]):
				"ring":
					var rr0 := float(sh["R"])
					var rw := float(sh["w"])
					a.draw_arc(pa, rr0 * _px, 0.0, TAU, 64, fill, 2.0 * rw * _px)
					a.draw_arc(pa, (rr0 + rw) * _px, 0.0, TAU, 64, edge, 3.0)
					a.draw_arc(pa, maxf(0.1, rr0 - rw) * _px, 0.0, TAU, 64, edge, 3.0)
					tag_pos = pa + Vector2(0, -(rr0 + rw) * _px - 6.0)
				"cone":
					var dv: Vector2 = sh["dir"]
					var cl_px := float(sh["len"]) * _px
					var half := float(sh["half"])
					var cpts := PackedVector2Array([pa])
					for k in 13:
						cpts.append(pa + Vector2.from_angle(dv.angle() - half + 2.0 * half * float(k) / 12.0) * cl_px)
					a.draw_colored_polygon(cpts, fill)
					a.draw_polyline(cpts + PackedVector2Array([pa]), edge, 3.0)
					tag_pos = pa + dv * cl_px
				"volley":
					for cp in sh["cs"]:
						var q := _pp(cp)
						a.draw_circle(q, float(sh["r"]) * _px, fill)
						a.draw_arc(q, float(sh["r"]) * _px, 0.0, TAU, 24, edge, 3.0)
						tag_pos = q + Vector2(0, -float(sh["r"]) * _px - 6.0)
				_:
					var hw := float(sh["w"])
					for sg in sh["segs"]:
						var sa: Array = sg
						var s0 := _pp(sa[0])
						var s1 := _pp(sa[1])
						a.draw_line(s0, s1, fill, 2.0 * hw * _px)
						a.draw_line(s0, s1, inner, 0.28 * _px)
						a.draw_line(s0, s1, edge, 2.0)
						tag_pos = s1
		"circle":
			var r := float(sh["r"]) * _px
			a.draw_circle(pa, r, fill)
			a.draw_arc(pa, r * 0.6, 0.0, TAU, 28, inner, 2.0)
			var oc := c
			if hit_flash and sh.get("hit", false) and _t >= _t_dmg:
				oc = Color(1, 1, 1, alpha)
			a.draw_arc(pa, r, 0.0, TAU, 40, oc, 3.0)
			if str(sh["type"]) == "ULTIMATE":
				a.draw_arc(pa, r * 1.12, 0.0, TAU, 40, Color(c.r, c.g, c.b, alpha * 0.6), 2.0)
			# fio ligando o lancador ao feitico (tracejado que corre ate o alvo)
			var dist := po.distance_to(pa)
			if dist > 6.0:
				var dir := (pa - po) / dist
				var off := fmod(Time.get_ticks_msec() * 0.06, 16.0)
				var d0 := 0.4 * _px + off - 16.0
				while d0 < dist - r * 0.9:
					var s0 := maxf(d0, 0.4 * _px)
					var s1 := minf(d0 + 9.0, dist - r * 0.9)
					if s1 > s0:
						a.draw_line(po + dir * s0, po + dir * s1, c, 3.0)
					d0 += 16.0
			tag_pos = pa + Vector2(0, -r - 6.0)
	# etiqueta com o nome de quem lancou, junto ao feitico
	if SHOW_CAST_TAG and tag_pos.x < 1.0e8:
		var tag := str(_f[o]["cname"]).to_upper()
		var tc := acc_c.lightened(0.3)
		tc.a = alpha
		_say(tag_pos + Vector2(-90, -4), tag, HORIZONTAL_ALIGNMENT_CENTER, 180, 17, tc, 4, Color(0, 0, 0, alpha * 0.95))


func _native_text(f: Dictionary) -> String:
	var c: Dictionary = f["cls"]
	var nm := str(c.get("native_name", ""))
	if nm == "":
		return ""
	return "★ %s: %s" % [nm, str(c.get("native_desc", ""))]
