class_name Caixa
extends Node3D
## Caixa registradora + fila.
##
## O Caixa é o "dono" da fila: os clientes não se coordenam entre si,
## eles só obedecem à vaga que o caixa manda (padrão Mediator).
##
## Estrutura esperada:
##   Caixa (este script)
##   ├── PontoAtendimento (Marker3D)  -> 1ª vaga da fila
##   ├── Operador (modelo do funcionário, opcional)
##   └── ...

signal venda_realizada(valor: float, posicao: Vector3)

## Direção (local) em que a fila cresce a partir do PontoAtendimento.
@export var direcao_fila: Vector3 = Vector3.LEFT
@export var espaco_entre_vagas: float = 1.0
@export var max_vagas: int = 6
@export var tempo_base_atendimento: float = 0.6
@export var tempo_por_item: float = 0.25
@export var tamanho: Vector2i = Vector2i(1, 2)

var _fila: Array[Cliente] = []
var _atendendo: bool = false

@onready var _ponto_atendimento: Marker3D = $PontoAtendimento
@onready var _anim_operador: AnimationPlayer = _buscar_animacao(get_node_or_null("Operador"))


func _ready() -> void:
	if _anim_operador:
		_anim_operador.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
		_anim_operador.play("idle")


func entrar_na_fila(cliente: Cliente) -> void:
	_fila.append(cliente)
	_atualizar_vagas()


## O cliente avisa quando chegou à vaga dele.
func cliente_chegou(cliente: Cliente) -> void:
	if not _atendendo and not _fila.is_empty() and _fila.front() == cliente:
		_atender(cliente)


func posicao_vaga(indice: int) -> Vector3:
	var direcao_global := (global_basis * direcao_fila).normalized()
	indice = mini(indice, max_vagas - 1)
	return _ponto_atendimento.global_position + direcao_global * espaco_entre_vagas * indice


func celulas_ocupadas() -> Array[Vector2i]:
	return Grade.celulas_ocupadas(global_transform, tamanho)


func _atualizar_vagas() -> void:
	for i in _fila.size():
		_fila[i].definir_vaga_fila(posicao_vaga(i), i == 0)


func _atender(cliente: Cliente) -> void:
	_atendendo = true
	if _anim_operador:
		_anim_operador.play("interact-right")
	await get_tree().create_timer(tempo_base_atendimento + tempo_por_item * cliente.quantidade_itens()).timeout
	if _anim_operador:
		_anim_operador.play("idle")
	var valor := cliente.pagar()
	GameManager.registrar_venda(valor)
	venda_realizada.emit(valor, _ponto_atendimento.global_position)
	_fila.pop_front()
	_atendendo = false
	cliente.liberar()
	_atualizar_vagas()


static func _buscar_animacao(raiz: Node) -> AnimationPlayer:
	if raiz == null:
		return null
	var achados := raiz.find_children("*", "AnimationPlayer", true, false)
	return achados[0] if not achados.is_empty() else null
