class_name EstacaoCestas
extends Node3D
## Ponto na entrada onde o cliente pega cestinha ou carrinho.
##
## Estrutura esperada:
##   EstacaoCestas (este script)
##   ├── PontoRetirada (Marker3D) -> onde o cliente para
##   └── modelos (cestas empilhadas, carrinhos)

@export var tamanho: Vector2i = Vector2i(1, 2)

@onready var _ponto_retirada: Marker3D = $PontoRetirada


func ponto_retirada() -> Vector3:
	return _ponto_retirada.global_position


func celulas_ocupadas() -> Array[Vector2i]:
	return Grade.celulas_ocupadas(global_transform, tamanho)
