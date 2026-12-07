class_name Cliente
extends Node3D
## Cliente do mercado: uma MÁQUINA DE ESTADOS.
##
##  ENTRANDO ─► PEGANDO_CESTA ─► INDO_EXPOSITOR ◄─► PEGANDO_ITEM
##                                    │ (lista acabou)
##                                    ▼
##                 SAINDO ◄─ PAGANDO ◄─ NA_FILA ◄─ INDO_CAIXA
##
## Cada estado só sabe para qual estado ir depois. O "andar até X" é
## genérico: recebe um destino e um Callable que é chamado na chegada.
##
## O cliente NÃO é um corpo físico (CharacterBody3D): ele segue um
## caminho calculado pela grade do Mercado. Mais leve no celular e
## sem clientes "empurrando" uns aos outros.

enum Estado { ENTRANDO, PEGANDO_CESTA, INDO_EXPOSITOR, PEGANDO_ITEM, INDO_CAIXA, NA_FILA, PAGANDO, SAINDO }

const CENA_CESTA := preload("res://models/kenney_mini-market/Models/GLB format/shopping-basket.glb")
const CENA_CARRINHO := preload("res://models/kenney_mini-market/Models/GLB format/shopping-cart.glb")
## Até essa quantidade de itens o cliente usa cestinha; acima disso, carrinho.
const LIMITE_CESTA := 2
## Distribuição do tamanho da lista de compras (mais chance de listas pequenas).
const TAMANHOS_LISTA := [1, 1, 2, 2, 2, 3, 3, 4, 5]
const CORES_ROUPA := [
	Color(1.0, 1.0, 1.0), Color(1.0, 0.5, 0.5), Color(0.5, 0.68, 1.0),
	Color(1.0, 0.82, 0.3), Color(0.55, 1.0, 0.5), Color(0.78, 0.55, 1.0),
	Color(1.0, 0.62, 0.28),
]

@export var velocidade: float = 1.1

var estado: Estado = Estado.ENTRANDO
var mercado: Mercado
## Segundos desde que nasceu (usado pelo teste automático para achar clientes travados).
var idade: float = 0.0

var _lista_compras: Array[Expositor] = []
var _itens: Array[Expositor] = []
var _valor_total: float = 0.0
var _usa_carrinho: bool = false

var _caminho: PackedVector3Array = PackedVector3Array()
var _indice_caminho: int = 0
var _ao_chegar: Callable = Callable()

var _vaga_fila: Vector3 = Vector3.INF
var _primeiro_da_fila: bool = false

var _anim: AnimationPlayer
var _recipiente: Node3D
var _tween_balao: Tween

## Malha da sombrinha redonda, criada uma vez e compartilhada por todos os clientes.
static var _malha_sombra: PlaneMesh

@onready var _modelo: Node3D = $Modelo
@onready var _mao: Node3D = $Mao
@onready var _frente: Node3D = $Frente
@onready var _balao: Label3D = $Balao


func _ready() -> void:
	add_to_group("clientes")
	_preparar_animacoes()
	_pintar_roupa()
	_criar_sombra()
	_montar_lista_compras()
	_balao.visible = false
	estado = Estado.ENTRANDO
	_andar_ate(mercado.estacao.ponto_retirada(), _pegar_recipiente)


func _process(delta: float) -> void:
	idade += delta
	if _caminho.is_empty():
		return
	var alvo := _caminho[_indice_caminho]
	var para_alvo := alvo - global_position
	para_alvo.y = 0.0
	var distancia := para_alvo.length()
	var passo := velocidade * delta
	if distancia <= passo:
		global_position = Vector3(alvo.x, 0.0, alvo.z)
		_indice_caminho += 1
		if _indice_caminho >= _caminho.size():
			_chegou()
		return
	var direcao := para_alvo / distancia
	global_position += direcao * passo
	_virar_para_direcao(direcao, delta)


# --- API usada pelo Caixa ------------------------------------------------------

func quantidade_itens() -> int:
	return _itens.size()


func definir_vaga_fila(posicao: Vector3, primeiro: bool) -> void:
	var mudou := not posicao.is_equal_approx(_vaga_fila)
	_vaga_fila = posicao
	_primeiro_da_fila = primeiro
	if mudou:
		estado = Estado.INDO_CAIXA
		_andar_ate(posicao, _chegou_na_vaga)
	elif estado == Estado.NA_FILA and primeiro:
		mercado.caixa.cliente_chegou(self)


func pagar() -> float:
	estado = Estado.PAGANDO
	_tocar("emote-yes")
	return _valor_total


func liberar() -> void:
	_sair(true)


# --- Estados -----------------------------------------------------------------------

func _pegar_recipiente() -> void:
	estado = Estado.PEGANDO_CESTA
	_olhar_para(mercado.estacao.global_position)
	_tocar("interact-right")
	await get_tree().create_timer(0.6).timeout
	if _usa_carrinho:
		_recipiente = CENA_CARRINHO.instantiate()
		_frente.add_child(_recipiente)
	else:
		_recipiente = CENA_CESTA.instantiate()
		_mao.add_child(_recipiente)
	_proximo_item()


func _proximo_item() -> void:
	while not _lista_compras.is_empty():
		var expositor: Expositor = _lista_compras.pop_front()
		if is_instance_valid(expositor) and expositor.disponivel():
			estado = Estado.INDO_EXPOSITOR
			_andar_ate(expositor.ponto_aleatorio(), _pegar_item.bind(expositor))
			return
	_ir_para_caixa()


func _pegar_item(expositor: Expositor) -> void:
	estado = Estado.PEGANDO_ITEM
	_olhar_para(expositor.global_position)
	_tocar("pick-up")
	await get_tree().create_timer(expositor.tempo_para_pegar).timeout
	if expositor.pegar_item():
		_itens.append(expositor)
		_valor_total += expositor.preco
		_colocar_item_no_recipiente(expositor.cor_produto)
	else:
		_mostrar_balao("Acabou!", Color(1.0, 0.4, 0.4))
		_tocar("emote-no")
		await get_tree().create_timer(0.8).timeout
	_proximo_item()


func _ir_para_caixa() -> void:
	if _itens.is_empty():
		_mostrar_balao("Não tinha nada...", Color(1.0, 0.8, 0.4))
		_sair(false)
		return
	estado = Estado.INDO_CAIXA
	mercado.caixa.entrar_na_fila(self)


func _chegou_na_vaga() -> void:
	estado = Estado.NA_FILA
	# O primeiro olha para o caixa; os outros olham para a frente da fila.
	_olhar_para(mercado.caixa.global_position if _primeiro_da_fila else mercado.caixa.posicao_vaga(0))
	if _primeiro_da_fila:
		mercado.caixa.cliente_chegou(self)


func _sair(satisfeito: bool) -> void:
	estado = Estado.SAINDO
	if satisfeito:
		_mostrar_balao("Obrigado!", Color(0.6, 1.0, 0.6))
	_andar_ate(mercado.posicao_saida(), queue_free)


# --- Movimento ------------------------------------------------------------------------

func _andar_ate(destino: Vector3, ao_chegar: Callable) -> void:
	_caminho = mercado.caminho(global_position, destino)
	_indice_caminho = 0
	_ao_chegar = ao_chegar
	if _caminho.is_empty():
		push_warning("Cliente sem caminho até %s" % destino)
		_chegou()
		return
	_tocar("walk")


func _chegou() -> void:
	_caminho = PackedVector3Array()
	_tocar("idle")
	var callback := _ao_chegar
	_ao_chegar = Callable()
	if callback.is_valid():
		callback.call()


func _virar_para_direcao(direcao: Vector3, delta: float) -> void:
	# Os modelos da Kenney olham para +Z, por isso atan2(x, z).
	var angulo := atan2(direcao.x, direcao.z)
	rotation.y = lerp_angle(rotation.y, angulo, minf(1.0, delta * 12.0))


func _olhar_para(alvo: Vector3) -> void:
	var direcao := alvo - global_position
	direcao.y = 0.0
	if direcao.length_squared() > 0.0001:
		rotation.y = atan2(direcao.x, direcao.z)


# --- Visual -----------------------------------------------------------------------------

func _preparar_animacoes() -> void:
	var players := _modelo.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	_anim = players[0]
	# Animações importadas do .glb vêm sem loop; ligamos nas que precisam.
	for nome in ["walk", "idle"]:
		if _anim.has_animation(nome):
			_anim.get_animation(nome).loop_mode = Animation.LOOP_LINEAR


func _tocar(nome: String) -> void:
	if _anim and _anim.has_animation(nome) and _anim.current_animation != nome:
		_anim.play(nome, 0.15)


func _pintar_roupa() -> void:
	# Cada cliente ganha um tom de roupa diferente (o corpo é tingido; a cabeça não).
	var cor: Color = CORES_ROUPA.pick_random()
	for malha: MeshInstance3D in _modelo.find_children("*", "MeshInstance3D", true, false):
		if not malha.name.begins_with("body"):
			continue
		var material := malha.get_active_material(0)
		if material is StandardMaterial3D:
			var copia: StandardMaterial3D = material.duplicate()
			copia.albedo_color = cor
			malha.material_override = copia
	var escala := randf_range(0.92, 1.08)
	_modelo.scale = Vector3.ONE * escala


## Sombra "de mentirinha": um círculo escuro e desfocado no chão.
## Mais barato que sombra em tempo real e combina com o estilo fofo.
func _criar_sombra() -> void:
	if _malha_sombra == null:
		var gradiente := Gradient.new()
		gradiente.set_color(0, Color(0, 0, 0, 0.35))
		gradiente.set_color(1, Color(0, 0, 0, 0))
		var textura := GradientTexture2D.new()
		textura.gradient = gradiente
		textura.fill = GradientTexture2D.FILL_RADIAL
		textura.fill_from = Vector2(0.5, 0.5)
		textura.fill_to = Vector2(0.5, 0.0)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_texture = textura
		_malha_sombra = PlaneMesh.new()
		_malha_sombra.size = Vector2(0.6, 0.6)
		_malha_sombra.material = material
	var sombra := MeshInstance3D.new()
	sombra.name = "Sombra"
	sombra.mesh = _malha_sombra
	sombra.position.y = 0.03
	sombra.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sombra)


func _montar_lista_compras() -> void:
	var opcoes := mercado.expositores_disponiveis()
	var quantidade: int = TAMANHOS_LISTA.pick_random()
	for i in quantidade:
		if opcoes.is_empty():
			break
		_lista_compras.append(opcoes.pick_random())
	_usa_carrinho = _lista_compras.size() > LIMITE_CESTA


func _colocar_item_no_recipiente(cor: Color) -> void:
	if _recipiente == null:
		return
	var caixinha := MeshInstance3D.new()
	var malha := BoxMesh.new()
	malha.size = Vector3(0.07, 0.07, 0.07)
	var material := StandardMaterial3D.new()
	material.albedo_color = cor
	malha.material = material
	caixinha.mesh = malha
	var n := _itens.size() - 1
	if _usa_carrinho:
		caixinha.position = Vector3(-0.05 + (n % 2) * 0.1, 0.27 + floori(n / 2.0) * 0.07, -0.08 + (n % 3) * 0.08)
	else:
		caixinha.position = Vector3(-0.04 + n * 0.08, 0.16, 0.0)
	_recipiente.add_child(caixinha)


func _mostrar_balao(texto: String, cor: Color) -> void:
	_balao.text = texto
	_balao.modulate = cor
	_balao.visible = true
	if _tween_balao:
		_tween_balao.kill()
	_tween_balao = create_tween()
	_tween_balao.tween_interval(1.4)
	_tween_balao.tween_callback(_balao.hide)
