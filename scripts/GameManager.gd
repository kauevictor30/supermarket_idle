extends Node

# Sinais para a UI saber quando atualizar
signal dinheiro_mudou(valor)
signal estoque_zerado

var dinheiro: float = 100.0
var estoque_total: int = 50 

func adicionar_dinheiro(valor: float):
	dinheiro += valor
	dinheiro_mudou.emit(dinheiro)

func consumir_estoque(quantidade: int):
	estoque_total -= quantidade
	if estoque_total <= 0:
		estoque_total = 0
		estoque_zerado.emit()
		print("GAME OVER: Estoque acabou!")
