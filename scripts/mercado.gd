class_name Mercado
extends Node3D
## Nó raiz da fase. É o "orquestrador": conhece as peças e liga uma na outra.
##
## Responsabilidades:
##   - montar a grade de navegação (AStarGrid2D) a partir dos móveis
##   - gerar clientes de tempos em tempos (spawner)
##   - repositor automático (melhoria comprada)
##   - traduzir "toque na tela" em "móvel selecionado" para a HUD
##
## Por que AStarGrid2D e não NavigationMesh? A loja é uma grade de
## ladrilhos 1x1. A grade é determinística, não precisa "bakear" no
## editor e é baratíssima no celular.

const CENA_CLIENTE := preload("res://entities/cliente.tscn")
const MAX_CLIENTES := 14
const INTERVALO_REPOSITOR := 3.0
## O repositor age quando o estoque cai abaixo desta fração.
const LIMITE_REPOSITOR := 0.3

var _astar := AStarGrid2D.new()
## Célula -> móvel que ocupa a célula (para saber o que foi tocado).
var _moveis_por_celula: Dictionary = {}
var _timer_clientes: Timer

@onready var construtor: ConstrutorLoja = $Construtor
@onready var caixa: Caixa = $Caixa
@onready var estacao: EstacaoCestas = $EstacaoCestas
@onready var camera: CameraIso = $Camera
@onready var hud: Hud = $Hud
@onready var _clientes: Node3D = $Clientes


func _ready() -> void:
	_montar_grade()

	_timer_clientes = _novo_timer(GameManager.intervalo_clientes(), _gerar_cliente)
	_novo_timer(INTERVALO_REPOSITOR, _repositor_automatico)
	GameManager.melhorias_mudaram.connect(func() -> void:
		_timer_clientes.wait_time = GameManager.intervalo_clientes())

	camera.toque_no_mundo.connect(_ao_tocar_mundo)
	camera.ponto_bloqueado_pela_ui = hud.ponto_sobre_ui
	caixa.venda_realizada.connect(_ao_vender)

	var argumentos := OS.get_cmdline_user_args()
	if "--smoke-test" in argumentos:
		add_child(TesteFumaca.new(self))
	elif "--capturas" in argumentos:
		add_child(CapturaTela.new(self))

	_gerar_cliente()


# --- API para os clientes ----------------------------------------------------------

func expositores() -> Array[Expositor]:
	var lista: Array[Expositor] = []
	for no in get_tree().get_nodes_in_group("expositores"):
		lista.append(no as Expositor)
	return lista


func expositores_disponiveis() -> Array[Expositor]:
	var lista: Array[Expositor] = []
	for expositor in expositores():
		if expositor.disponivel():
			lista.append(expositor)
	return lista


func posicao_entrada() -> Vector3:
	return Grade.centro_de(ConstrutorLoja.CELULA_ENTRADA_RUA)


func posicao_saida() -> Vector3:
	return Grade.centro_de(ConstrutorLoja.CELULA_SAIDA_RUA)


## Caminho (lista de pontos no chão) de `de` até `ate`, desviando dos móveis.
## Retorna vazio se não houver caminho.
func caminho(de: Vector3, ate: Vector3) -> PackedVector3Array:
	var limite := ConstrutorLoja.TAMANHO_GRADE - Vector2i.ONE
	var origem := Grade.celula_de(de).clamp(Vector2i.ZERO, limite)
	var destino := Grade.celula_de(ate).clamp(Vector2i.ZERO, limite)
	var resultado := PackedVector3Array()
	if _astar.is_point_solid(origem) or _astar.is_point_solid(destino):
		return resultado
	var pontos := _astar.get_point_path(origem, destino)
	if pontos.is_empty():
		return resultado
	# Pulamos o 1º ponto (é a célula onde o cliente já está) e terminamos
	# exatamente no destino pedido, que pode não ser o centro da célula.
	for i in range(1, pontos.size() - 1):
		resultado.append(Vector3(pontos[i].x, 0.0, pontos[i].y))
	resultado.append(Vector3(ate.x, 0.0, ate.z))
	return resultado


func texto_flutuante(texto: String, posicao: Vector3, cor: Color) -> void:
	var rotulo := Label3D.new()
	rotulo.text = texto
	rotulo.modulate = cor
	rotulo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	rotulo.no_depth_test = true
	rotulo.font_size = 64
	rotulo.outline_size = 16
	rotulo.pixel_size = 0.004
	rotulo.position = posicao
	add_child(rotulo)
	var tween := rotulo.create_tween().set_parallel()
	tween.tween_property(rotulo, "position:y", posicao.y + 0.8, 1.2)
	tween.tween_property(rotulo, "modulate:a", 0.0, 1.2).set_delay(0.4)
	tween.chain().tween_callback(rotulo.queue_free)


# --- Interno ---------------------------------------------------------------------------

func _montar_grade() -> void:
	_astar.region = Rect2i(Vector2i.ZERO, ConstrutorLoja.TAMANHO_GRADE)
	_astar.cell_size = Vector2.ONE
	_astar.offset = Vector2(0.5, 0.5)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()

	for celula in construtor.celulas_bloqueadas():
		_bloquear(celula)
	for celula in caixa.celulas_ocupadas() + estacao.celulas_ocupadas():
		_bloquear(celula)
	for expositor in expositores():
		for celula in expositor.celulas_ocupadas():
			_bloquear(celula)
			_moveis_por_celula[celula] = expositor


func _bloquear(celula: Vector2i) -> void:
	if _astar.is_in_boundsv(celula):
		_astar.set_point_solid(celula)


func _novo_timer(segundos: float, ao_terminar: Callable) -> Timer:
	var timer := Timer.new()
	timer.wait_time = segundos
	timer.autostart = true
	timer.timeout.connect(ao_terminar)
	add_child(timer)
	return timer


func _gerar_cliente() -> void:
	if _clientes.get_child_count() >= MAX_CLIENTES or expositores_disponiveis().is_empty():
		return
	var cliente: Cliente = CENA_CLIENTE.instantiate()
	cliente.mercado = self
	cliente.position = posicao_entrada()
	_clientes.add_child(cliente)


func _repositor_automatico() -> void:
	if not GameManager.tem_repositor:
		return
	for expositor in expositores_disponiveis():
		var acabando := expositor.estoque <= expositor.capacidade * LIMITE_REPOSITOR
		if acabando and GameManager.pode_pagar(expositor.custo_reposicao()):
			expositor.repor()


func _ao_vender(valor: float, posicao: Vector3) -> void:
	texto_flutuante("+R$ %d" % roundi(valor), posicao + Vector3.UP * 0.9, Color(0.55, 1.0, 0.55))


func _ao_tocar_mundo(posicao: Vector3) -> void:
	var movel: Expositor = _moveis_por_celula.get(Grade.celula_de(posicao))
	if movel:
		hud.selecionar(movel)
	else:
		hud.fechar_painel()
