class_name TesteFumaca
extends Node
## Teste automático ("smoke test") rodado no CI antes de gerar o APK.
##
## Ativado com:  godot --headless --path . -- --smoke-test
##
## Roda o jogo de verdade, acelerado, e confere se o ciclo principal
## funciona: clientes entram, compram, pagam e saem sem travar.
## Sai com código 0 (passou) ou 1 (falhou), que o CI entende.

const ACELERACAO := 8.0
const DURACAO_SIMULADA := 240.0
const MIN_CLIENTES_ATENDIDOS := 10
## Nenhum cliente deveria ficar mais que isso dentro da loja.
const IDADE_MAXIMA_CLIENTE := 120.0

var _mercado: Mercado
var _tempo := 0.0
var _falhas: PackedStringArray = []


func _init(mercado: Mercado) -> void:
	_mercado = mercado
	name = "TesteFumaca"


func _ready() -> void:
	Engine.time_scale = ACELERACAO
	print("[teste] iniciando: %ds simulados a %dx" % [DURACAO_SIMULADA, ACELERACAO])
	_verificar_caminhos()
	# Exercita as compras da HUD pelo mesmo código que os botões usam.
	GameManager.adicionar_dinheiro(2000.0)
	for expositor in _mercado.expositores():
		expositor.desbloquear()
	GameManager.comprar_marketing()
	GameManager.comprar_repositor()


func _process(delta: float) -> void:
	_tempo += delta
	for cliente: Cliente in _mercado.get_tree().get_nodes_in_group("clientes"):
		if cliente.idade > IDADE_MAXIMA_CLIENTE:
			_falhas.append("cliente travado no estado %s" % Cliente.Estado.keys()[cliente.estado])
			cliente.queue_free()
	if _tempo >= DURACAO_SIMULADA:
		_finalizar()


func _verificar_caminhos() -> void:
	var entrada := _mercado.posicao_entrada()
	var destinos := {
		"estação de cestas": _mercado.estacao.ponto_retirada(),
		"caixa": _mercado.caixa.posicao_vaga(0),
		"saída": _mercado.posicao_saida(),
	}
	for expositor in _mercado.expositores():
		destinos[expositor.nome_produto] = expositor.ponto_aleatorio()
	for nome: String in destinos:
		if _mercado.caminho(entrada, destinos[nome]).is_empty():
			_falhas.append("sem caminho da entrada até %s" % nome)


func _finalizar() -> void:
	set_process(false)
	Engine.time_scale = 1.0
	var atendidos := GameManager.clientes_atendidos
	print("[teste] clientes atendidos: %d | dinheiro: R$ %.0f" % [atendidos, GameManager.dinheiro])
	for expositor in _mercado.expositores():
		print("[teste]   %s: %d/%d" % [expositor.nome_produto, expositor.estoque, expositor.capacidade])
	if atendidos < MIN_CLIENTES_ATENDIDOS:
		_falhas.append("poucos clientes atendidos (%d < %d)" % [atendidos, MIN_CLIENTES_ATENDIDOS])
	if _falhas.is_empty():
		print("SMOKE TEST OK")
		get_tree().quit(0)
	else:
		for falha in _falhas:
			printerr("[teste] FALHA: ", falha)
		print("SMOKE TEST FAILED")
		get_tree().quit(1)
