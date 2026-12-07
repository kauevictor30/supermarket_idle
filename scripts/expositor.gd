class_name Expositor
extends Node3D
## Expositor = qualquer móvel que tem produto para vender
## (gôndola, freezer, banca de hortifrúti...).
##
## Um ÚNICO script serve para todos: o que muda são os dados (@export).
## Isso é "composição por dados": para criar um expositor novo você
## duplica a cena, troca o modelo 3D e ajusta os valores no Inspetor.
##
## Estrutura esperada da cena:
##   Expositor (Node3D, este script)
##   ├── Modelos...            (qualquer coisa visual)
##   ├── Ponto1, Ponto2 ...    (Marker3D: onde o cliente fica para pegar o item)
##   └── Rotulo                (Label3D com nome e estoque)

signal estado_mudou(expositor: Expositor)

const AUMENTO_CAPACIDADE := 6

@export var id: StringName = &"expositor"
@export var nome_produto: String = "Produto"
@export var preco: float = 5.0
## Quanto custa para o mercado repor UMA unidade.
@export var custo_unitario: float = 2.0
@export var capacidade: int = 10
@export var estoque: int = 10
## 0 = já começa desbloqueado.
@export var custo_desbloqueio: float = 0.0
@export var cor_produto: Color = Color.WHITE
@export var tempo_para_pegar: float = 0.8
## Quantas células (1x1 m) o móvel ocupa no chão: x = largura, y = profundidade.
@export var tamanho: Vector2i = Vector2i(1, 1)

var nivel: int = 1
var desbloqueado: bool = true
var _pontos: Array[Vector3] = []

## Material compartilhado que "acinzenta" o móvel bloqueado.
static var _material_bloqueado: StandardMaterial3D

@onready var _rotulo: Label3D = $Rotulo


func _ready() -> void:
	add_to_group("expositores")
	desbloqueado = custo_desbloqueio <= 0.0
	for filho in get_children():
		if filho is Marker3D:
			_pontos.append(filho.global_position)
	_aplicar_dados(GameManager.dados_expositor(id))
	_atualizar_visual()


# --- Regras de negócio ---------------------------------------------------------

func disponivel() -> bool:
	return desbloqueado


func tem_estoque() -> bool:
	return estoque > 0


## Chamado pelo cliente. Retorna true se conseguiu pegar o produto.
func pegar_item() -> bool:
	if not tem_estoque():
		return false
	estoque -= 1
	_notificar()
	return true


func custo_reposicao() -> float:
	return ceilf((capacidade - estoque) * custo_unitario)


func repor() -> bool:
	if estoque >= capacidade:
		return false
	if not GameManager.gastar(custo_reposicao()):
		return false
	estoque = capacidade
	_notificar()
	return true


func custo_ampliacao() -> float:
	return roundf(40.0 * pow(1.8, nivel - 1))


func ampliar() -> void:
	if not GameManager.gastar(custo_ampliacao()):
		return
	nivel += 1
	capacidade += AUMENTO_CAPACIDADE
	_notificar()


func desbloquear() -> void:
	if desbloqueado or not GameManager.gastar(custo_desbloqueio):
		return
	desbloqueado = true
	estoque = capacidade
	GameManager.mensagem.emit("%s liberado!" % nome_produto)
	_notificar()


func ponto_aleatorio() -> Vector3:
	if _pontos.is_empty():
		return global_position
	return _pontos.pick_random()


## Células da grade de navegação que o móvel bloqueia.
func celulas_ocupadas() -> Array[Vector2i]:
	return Grade.celulas_ocupadas(global_transform, tamanho)


# --- Persistência --------------------------------------------------------------

func para_dados() -> Dictionary:
	return {
		"estoque": estoque,
		"capacidade": capacidade,
		"nivel": nivel,
		"desbloqueado": desbloqueado,
	}


func _aplicar_dados(dados: Dictionary) -> void:
	if dados.is_empty():
		return
	estoque = dados.get("estoque", estoque)
	capacidade = dados.get("capacidade", capacidade)
	nivel = dados.get("nivel", nivel)
	desbloqueado = dados.get("desbloqueado", desbloqueado)


# --- Visual ----------------------------------------------------------------------

func _notificar() -> void:
	_atualizar_visual()
	estado_mudou.emit(self)


func _atualizar_visual() -> void:
	if not desbloqueado:
		_rotulo.text = "%s\nLIBERAR: R$ %d" % [nome_produto, int(custo_desbloqueio)]
		_rotulo.modulate = Color(1, 1, 1, 0.85)
	else:
		_rotulo.text = "%s\n%d/%d" % [nome_produto, estoque, capacidade]
		var proporcao := float(estoque) / maxf(1.0, capacidade)
		if estoque == 0:
			_rotulo.modulate = Color(1.0, 0.35, 0.35)
		elif proporcao < 0.3:
			_rotulo.modulate = Color(1.0, 0.8, 0.3)
		else:
			_rotulo.modulate = Color.WHITE
	# Móvel bloqueado fica acinzentado: uma camada (overlay) cinza por cima
	# do material original. Funciona em qualquer renderer, inclusive no
	# Compatibility, que é o usado no celular.
	var overlay: Material = null if desbloqueado else _obter_material_bloqueado()
	for malha: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		malha.material_overlay = overlay


static func _obter_material_bloqueado() -> StandardMaterial3D:
	if _material_bloqueado == null:
		_material_bloqueado = StandardMaterial3D.new()
		_material_bloqueado.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material_bloqueado.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material_bloqueado.albedo_color = Color(0.6, 0.63, 0.68, 0.7)
	return _material_bloqueado
