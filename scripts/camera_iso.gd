class_name CameraIso
extends Camera3D
## Câmera isométrica (ortográfica) que NÃO gira: só move (pan) e dá zoom.
##
## Controles:
##   Celular: 1 dedo arrasta | 2 dedos = pinça (zoom) | toque rápido = selecionar
##   PC:      botão esquerdo arrasta | roda do mouse = zoom | clique = selecionar
##
## A câmera não sabe o que é um "expositor": ela só avisa ONDE no chão
## o jogador tocou (sinal toque_no_mundo). Quem decide o que fazer é o Mercado.
## Isso mantém a câmera reutilizável em qualquer outro jogo.

signal toque_no_mundo(posicao: Vector3)

const DISTANCIA_MAX_TOQUE := 14.0
const DURACAO_MAX_TOQUE := 0.35

@export var alvo: Vector3 = Vector3(4.8, 0.0, 3.8)
## Ângulos clássicos de isométrico: 45° na horizontal, ~35° de inclinação.
@export var angulo_horizontal: float = 45.0
@export var inclinacao: float = 35.264
@export var distancia: float = 30.0
@export var zoom_inicial: float = 8.0
@export var zoom_minimo: float = 3.5
@export var zoom_maximo: float = 12.0
@export var limite_min: Vector2 = Vector2(-1.0, -1.0)
@export var limite_max: Vector2 = Vector2(10.0, 11.0)
## Altura do plano usado para descobrir o que foi tocado (meia altura dos móveis).
@export var altura_toque: float = 0.3

## Função (Vector2) -> bool que diz se o ponto está em cima da HUD.
var ponto_bloqueado_pela_ui: Callable = Callable()

var _dedos: Dictionary = {}          # índice do dedo -> posição atual
var _distancia_pinca := 0.0
var _inicio_toque := Vector2.ZERO
var _tempo_inicio_toque := 0.0
var _movimento_toque := 0.0
var _arrastando_mouse := false


func _ready() -> void:
	projection = PROJECTION_ORTHOGONAL
	size = zoom_inicial
	near = 0.1
	far = 100.0
	_atualizar_transform()


func _unhandled_input(evento: InputEvent) -> void:
	if evento is InputEventScreenTouch:
		_ao_tocar(evento)
	elif evento is InputEventScreenDrag:
		_ao_arrastar_dedo(evento)
	elif evento is InputEventMouse and evento.device != InputEvent.DEVICE_ID_EMULATION:
		# Ignoramos o "mouse falso" que o Godot gera a partir do toque,
		# senão cada toque seria processado duas vezes.
		_ao_usar_mouse(evento)


## Centraliza a câmera num ponto (e opcionalmente muda o zoom).
func focar(novo_alvo: Vector3, novo_zoom: float = size) -> void:
	alvo = novo_alvo
	size = clampf(novo_zoom, zoom_minimo, zoom_maximo)
	_atualizar_transform()


# --- Toque (celular) ---------------------------------------------------------------

func _ao_tocar(evento: InputEventScreenTouch) -> void:
	if evento.pressed:
		_dedos[evento.index] = evento.position
		if _dedos.size() == 1:
			_comecar_gesto(evento.position)
		elif _dedos.size() == 2:
			_distancia_pinca = _distancia_entre_dedos()
	else:
		var era_toque_unico := _dedos.size() == 1
		_dedos.erase(evento.index)
		if era_toque_unico:
			_terminar_gesto(evento.position)


func _ao_arrastar_dedo(evento: InputEventScreenDrag) -> void:
	if not _dedos.has(evento.index):
		return
	_dedos[evento.index] = evento.position
	if _dedos.size() == 1:
		_movimento_toque += evento.relative.length()
		_mover(evento.relative)
	elif _dedos.size() == 2:
		# Pinça: gesto não é mais um "toque", então invalidamos a seleção.
		_movimento_toque = INF
		var nova_distancia := _distancia_entre_dedos()
		if _distancia_pinca > 0.0 and nova_distancia > 0.0:
			_aplicar_zoom(_distancia_pinca / nova_distancia)
		_distancia_pinca = nova_distancia


func _distancia_entre_dedos() -> float:
	var posicoes := _dedos.values()
	return (posicoes[0] as Vector2).distance_to(posicoes[1])


# --- Mouse (PC, para testar no editor) ---------------------------------------------

func _ao_usar_mouse(evento: InputEventMouse) -> void:
	if evento is InputEventMouseButton:
		var botao := evento as InputEventMouseButton
		match botao.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_aplicar_zoom(0.9)
			MOUSE_BUTTON_WHEEL_DOWN:
				_aplicar_zoom(1.1)
			MOUSE_BUTTON_LEFT:
				_arrastando_mouse = botao.pressed
				if botao.pressed:
					_comecar_gesto(botao.position)
				else:
					_terminar_gesto(botao.position)
	elif evento is InputEventMouseMotion and _arrastando_mouse:
		var movimento := evento as InputEventMouseMotion
		_movimento_toque += movimento.relative.length()
		_mover(movimento.relative)


# --- Lógica comum ---------------------------------------------------------------------

func _comecar_gesto(posicao: Vector2) -> void:
	_inicio_toque = posicao
	_tempo_inicio_toque = Time.get_ticks_msec() / 1000.0
	_movimento_toque = 0.0


func _terminar_gesto(posicao: Vector2) -> void:
	var duracao := Time.get_ticks_msec() / 1000.0 - _tempo_inicio_toque
	var foi_toque := _movimento_toque < DISTANCIA_MAX_TOQUE and duracao < DURACAO_MAX_TOQUE
	var sobre_ui: bool = ponto_bloqueado_pela_ui.is_valid() and ponto_bloqueado_pela_ui.call(posicao)
	if foi_toque and not sobre_ui:
		var ponto: Variant = _ponto_no_chao(posicao)
		if ponto != null:
			toque_no_mundo.emit(ponto)


## Arrastar a tela: o mundo acompanha o dedo.
func _mover(relativo: Vector2) -> void:
	var unidades_por_pixel := size / get_viewport().get_visible_rect().size.y
	var direita := Vector3(global_basis.x.x, 0.0, global_basis.x.z).normalized()
	var frente := Vector3(-global_basis.z.x, 0.0, -global_basis.z.z).normalized()
	# Na vertical o chão aparece "achatado" pela inclinação, por isso dividimos pelo seno.
	var fator_vertical := 1.0 / sin(deg_to_rad(inclinacao))
	alvo -= direita * relativo.x * unidades_por_pixel
	alvo += frente * relativo.y * unidades_por_pixel * fator_vertical
	alvo.x = clampf(alvo.x, limite_min.x, limite_max.x)
	alvo.z = clampf(alvo.z, limite_min.y, limite_max.y)
	_atualizar_transform()


func _aplicar_zoom(fator: float) -> void:
	size = clampf(size * fator, zoom_minimo, zoom_maximo)


func _atualizar_transform() -> void:
	var base := Basis.from_euler(Vector3(deg_to_rad(-inclinacao), deg_to_rad(angulo_horizontal), 0.0))
	global_transform = Transform3D(base, alvo + base.z * distancia)


func _ponto_no_chao(posicao_tela: Vector2) -> Variant:
	var origem := project_ray_origin(posicao_tela)
	var direcao := project_ray_normal(posicao_tela)
	return Plane(Vector3.UP, altura_toque).intersects_ray(origem, direcao)
