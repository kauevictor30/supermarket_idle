extends Node
## GameManager (Autoload / Singleton)
##
## Fonte única da verdade para o ESTADO GLOBAL do jogo:
##   - economia (dinheiro, vendas)
##   - melhorias globais (marketing, repositor)
##   - persistência (salvar/carregar em user://save.cfg)
##
## Quem quer saber de mudanças escuta os SINAIS (padrão Observer),
## assim a HUD não precisa ficar perguntando o valor a cada frame.

signal dinheiro_mudou(valor: float)
signal estatisticas_mudaram
signal melhorias_mudaram
signal mensagem(texto: String)

const CAMINHO_SAVE := "user://save.cfg"
const DINHEIRO_INICIAL := 60.0
const INTERVALO_AUTOSAVE := 15.0

const NIVEL_MAX_MARKETING := 8
const CUSTO_BASE_MARKETING := 80.0
const CUSTO_REPOSITOR := 400.0

var dinheiro: float = DINHEIRO_INICIAL
var clientes_atendidos: int = 0
var nivel_marketing: int = 0
var tem_repositor: bool = false

## Em modo de teste (CI) o jogo roda acelerado e não lê/grava save.
var modo_teste: bool = false

var _dados_expositores: Dictionary = {}


func _ready() -> void:
	var argumentos := OS.get_cmdline_user_args()
	modo_teste = "--smoke-test" in argumentos or "--capturas" in argumentos
	if not modo_teste:
		carregar()
		var timer := Timer.new()
		timer.wait_time = INTERVALO_AUTOSAVE
		timer.autostart = true
		timer.timeout.connect(salvar)
		add_child(timer)


func _notification(what: int) -> void:
	# No Android o app pode ser fechado a qualquer momento depois de ir
	# para segundo plano, então salvamos nesses dois eventos.
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		salvar()


# --- Economia ---------------------------------------------------------------

func pode_pagar(valor: float) -> bool:
	return dinheiro >= valor


## Tenta gastar. Retorna false (e avisa o jogador) se não houver dinheiro.
func gastar(valor: float) -> bool:
	if not pode_pagar(valor):
		mensagem.emit("Dinheiro insuficiente!")
		return false
	dinheiro -= valor
	dinheiro_mudou.emit(dinheiro)
	return true


func adicionar_dinheiro(valor: float) -> void:
	dinheiro += valor
	dinheiro_mudou.emit(dinheiro)


func registrar_venda(valor: float) -> void:
	adicionar_dinheiro(valor)
	clientes_atendidos += 1
	estatisticas_mudaram.emit()


# --- Melhorias globais --------------------------------------------------------

## Segundos entre a chegada de um cliente e outro.
func intervalo_clientes() -> float:
	return maxf(1.4, 5.0 * pow(0.82, nivel_marketing))


func custo_marketing() -> float:
	return roundf(CUSTO_BASE_MARKETING * pow(1.7, nivel_marketing))


func marketing_no_maximo() -> bool:
	return nivel_marketing >= NIVEL_MAX_MARKETING


func comprar_marketing() -> void:
	if marketing_no_maximo() or not gastar(custo_marketing()):
		return
	nivel_marketing += 1
	melhorias_mudaram.emit()
	mensagem.emit("Marketing nível %d: mais clientes!" % nivel_marketing)


func comprar_repositor() -> void:
	if tem_repositor or not gastar(CUSTO_REPOSITOR):
		return
	tem_repositor = true
	melhorias_mudaram.emit()
	mensagem.emit("Repositor contratado: ele repõe o estoque sozinho.")


# --- Persistência -------------------------------------------------------------

## Chamado por cada Expositor no _ready para recuperar o estado salvo.
func dados_expositor(id: StringName) -> Dictionary:
	return _dados_expositores.get(String(id), {})


func salvar() -> void:
	if modo_teste:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("economia", "dinheiro", dinheiro)
	cfg.set_value("economia", "clientes_atendidos", clientes_atendidos)
	cfg.set_value("melhorias", "nivel_marketing", nivel_marketing)
	cfg.set_value("melhorias", "tem_repositor", tem_repositor)
	for expositor in get_tree().get_nodes_in_group("expositores"):
		_dados_expositores[String(expositor.id)] = expositor.para_dados()
	cfg.set_value("expositores", "dados", _dados_expositores)
	cfg.save(CAMINHO_SAVE)


func carregar() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CAMINHO_SAVE) != OK:
		return
	dinheiro = cfg.get_value("economia", "dinheiro", DINHEIRO_INICIAL)
	clientes_atendidos = cfg.get_value("economia", "clientes_atendidos", 0)
	nivel_marketing = cfg.get_value("melhorias", "nivel_marketing", 0)
	tem_repositor = cfg.get_value("melhorias", "tem_repositor", false)
	_dados_expositores = cfg.get_value("expositores", "dados", {})


## Apaga o save e recarrega a cena: útil para testar a demo do zero.
func recomecar() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CAMINHO_SAVE))
	dinheiro = DINHEIRO_INICIAL
	clientes_atendidos = 0
	nivel_marketing = 0
	tem_repositor = false
	_dados_expositores = {}
	get_tree().reload_current_scene()
	dinheiro_mudou.emit(dinheiro)
	estatisticas_mudaram.emit()
	melhorias_mudaram.emit()
