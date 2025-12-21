extends StaticBody3D

@export var nome_item: String = "Suco"
@export var preco: float = 5.0
@export var estoque_atual: int = 10

# Posição onde o NPC deve ficar para pegar o item (adicione um Marker3D filho da prateleira)
@onready var ponto_interacao = $Marker3D 

func tem_estoque() -> bool:
	return estoque_atual > 0

func pegar_item() -> float:
	if estoque_atual > 0:
		estoque_atual -= 1
		GameManager.consumir_estoque(1)
		return preco
	return 0.0
