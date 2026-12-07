class_name Hud
extends CanvasLayer
## Interface do jogador, montada por código.
##
##   ┌──────────────┐                         ┌────────────────────┐
##   │ R$ 120  | 8  │                         │ Marketing  R$ 80   │
##   └──────────────┘                         │ Repositor  R$ 400  │
##                                            └────────────────────┘
##              ┌──────────────────────────────────┐
##              │ Salgadinhos                    X │
##              │ [██████████░░░░]  7/12           │
##              │ [ Repor R$ 8 ]  [ Ampliar R$ 40 ]│
##              └──────────────────────────────────┘
##
## A HUD só ESCUTA sinais (GameManager e Expositor) e chama métodos
## públicos. Ela nunca altera dinheiro/estoque diretamente: quem tem a
## regra de negócio é o dono do dado.

const COR_TEXTO := Color("2d3436")
const COR_DESTAQUE := Color("ff9f43")
const COR_DESTAQUE_ESCURA := Color("e17f1f")
const COR_VERDE := Color("26de81")
const COR_PAINEL := Color(1, 1, 1, 0.93)

var _selecionado: Expositor

var _rotulo_dinheiro: Label
var _rotulo_clientes: Label
var _painel_topo: PanelContainer
var _painel_melhorias: PanelContainer
var _botao_marketing: Button
var _botao_repositor: Button

var _painel_expositor: PanelContainer
var _titulo_expositor: Label
var _barra_estoque: ProgressBar
var _info_expositor: Label
var _botao_repor: Button
var _botao_ampliar: Button
var _botao_liberar: Button

var _aviso: Label
var _tween_aviso: Tween


func _ready() -> void:
	var raiz := Control.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.theme = _criar_tema()
	add_child(raiz)

	_criar_painel_topo(raiz)
	_criar_painel_melhorias(raiz)
	_criar_painel_expositor(raiz)
	_criar_aviso(raiz)

	GameManager.dinheiro_mudou.connect(func(_v: float) -> void: _atualizar_tudo())
	GameManager.estatisticas_mudaram.connect(_atualizar_tudo)
	GameManager.melhorias_mudaram.connect(_atualizar_tudo)
	GameManager.mensagem.connect(mostrar_aviso)
	_atualizar_tudo()


# --- API pública -----------------------------------------------------------------

func selecionar(expositor: Expositor) -> void:
	if _selecionado and _selecionado.estado_mudou.is_connected(_ao_mudar_expositor):
		_selecionado.estado_mudou.disconnect(_ao_mudar_expositor)
	_selecionado = expositor
	_selecionado.estado_mudou.connect(_ao_mudar_expositor)
	_painel_expositor.visible = true
	_atualizar_painel_expositor()


func fechar_painel() -> void:
	if _selecionado and _selecionado.estado_mudou.is_connected(_ao_mudar_expositor):
		_selecionado.estado_mudou.disconnect(_ao_mudar_expositor)
	_selecionado = null
	_painel_expositor.visible = false


## A câmera pergunta isso para não tratar um toque no botão como toque no mundo.
func ponto_sobre_ui(ponto: Vector2) -> bool:
	for painel: Control in [_painel_topo, _painel_melhorias, _painel_expositor]:
		if painel.visible and painel.get_global_rect().has_point(ponto):
			return true
	return false


func mostrar_aviso(texto: String) -> void:
	_aviso.text = texto
	_aviso.modulate.a = 1.0
	_aviso.visible = true
	if _tween_aviso:
		_tween_aviso.kill()
	_tween_aviso = create_tween()
	_tween_aviso.tween_interval(1.6)
	_tween_aviso.tween_property(_aviso, "modulate:a", 0.0, 0.5)
	_tween_aviso.tween_callback(_aviso.hide)


# --- Atualização --------------------------------------------------------------------

func _atualizar_tudo() -> void:
	_rotulo_dinheiro.text = "R$ " + _formatar(GameManager.dinheiro)
	var n := GameManager.clientes_atendidos
	_rotulo_clientes.text = "%d %s" % [n, "cliente atendido" if n == 1 else "clientes atendidos"]

	if GameManager.marketing_no_maximo():
		_botao_marketing.text = "Marketing MÁX"
		_botao_marketing.disabled = true
	else:
		var custo := GameManager.custo_marketing()
		_botao_marketing.text = "Marketing %d  ·  R$ %s" % [GameManager.nivel_marketing + 1, _formatar(custo)]
		_botao_marketing.disabled = not GameManager.pode_pagar(custo)

	if GameManager.tem_repositor:
		_botao_repositor.text = "Repositor contratado"
		_botao_repositor.disabled = true
	else:
		_botao_repositor.text = "Repositor  ·  R$ %s" % _formatar(GameManager.CUSTO_REPOSITOR)
		_botao_repositor.disabled = not GameManager.pode_pagar(GameManager.CUSTO_REPOSITOR)

	_atualizar_painel_expositor()


func _ao_mudar_expositor(_e: Expositor) -> void:
	_atualizar_painel_expositor()


func _atualizar_painel_expositor() -> void:
	if _selecionado == null:
		return
	var e := _selecionado
	_titulo_expositor.text = e.nome_produto
	_barra_estoque.max_value = e.capacidade
	_barra_estoque.value = e.estoque
	_barra_estoque.visible = e.desbloqueado

	_botao_liberar.visible = not e.desbloqueado
	_botao_repor.visible = e.desbloqueado
	_botao_ampliar.visible = e.desbloqueado

	if not e.desbloqueado:
		_info_expositor.text = "Libere para vender %s a R$ %s cada." % [e.nome_produto.to_lower(), _formatar(e.preco)]
		_botao_liberar.text = "Liberar  ·  R$ %s" % _formatar(e.custo_desbloqueio)
		_botao_liberar.disabled = not GameManager.pode_pagar(e.custo_desbloqueio)
		return

	_info_expositor.text = "Estoque %d/%d   ·   Preço R$ %s   ·   Nível %d" % [
		e.estoque, e.capacidade, _formatar(e.preco), e.nivel]
	var custo_repor := e.custo_reposicao()
	if e.estoque >= e.capacidade:
		_botao_repor.text = "Estoque cheio"
		_botao_repor.disabled = true
	else:
		_botao_repor.text = "Repor  ·  R$ %s" % _formatar(custo_repor)
		_botao_repor.disabled = not GameManager.pode_pagar(custo_repor)
	var custo_ampliar := e.custo_ampliacao()
	_botao_ampliar.text = "Ampliar +%d  ·  R$ %s" % [Expositor.AUMENTO_CAPACIDADE, _formatar(custo_ampliar)]
	_botao_ampliar.disabled = not GameManager.pode_pagar(custo_ampliar)


# --- Construção da interface ------------------------------------------------------

func _criar_painel_topo(raiz: Control) -> void:
	_painel_topo = PanelContainer.new()
	_painel_topo.position = Vector2(24, 24)
	raiz.add_child(_painel_topo)
	var linha := HBoxContainer.new()
	linha.add_theme_constant_override("separation", 32)
	_painel_topo.add_child(linha)
	_rotulo_dinheiro = _novo_rotulo(52, COR_TEXTO)
	linha.add_child(_rotulo_dinheiro)
	_rotulo_clientes = _novo_rotulo(30, COR_TEXTO.lightened(0.3))
	_rotulo_clientes.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	linha.add_child(_rotulo_clientes)


func _criar_painel_melhorias(raiz: Control) -> void:
	_painel_melhorias = PanelContainer.new()
	_painel_melhorias.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	_painel_melhorias.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	raiz.add_child(_painel_melhorias)
	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 10)
	_painel_melhorias.add_child(coluna)
	var titulo := _novo_rotulo(24, COR_TEXTO)
	titulo.text = "Melhorias"
	coluna.add_child(titulo)
	_botao_marketing = _novo_botao(GameManager.comprar_marketing)
	_botao_marketing.add_theme_font_size_override("font_size", 24)
	coluna.add_child(_botao_marketing)
	_botao_repositor = _novo_botao(GameManager.comprar_repositor)
	_botao_repositor.add_theme_font_size_override("font_size", 24)
	coluna.add_child(_botao_repositor)
	var recomecar := _novo_botao(GameManager.recomecar)
	recomecar.text = "Recomeçar do zero"
	recomecar.add_theme_font_size_override("font_size", 22)
	recomecar.flat = true
	recomecar.add_theme_color_override("font_color", COR_TEXTO.lightened(0.4))
	coluna.add_child(recomecar)


func _criar_painel_expositor(raiz: Control) -> void:
	_painel_expositor = PanelContainer.new()
	_painel_expositor.custom_minimum_size = Vector2(980, 0)
	_painel_expositor.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 24)
	_painel_expositor.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_painel_expositor.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_painel_expositor.visible = false
	raiz.add_child(_painel_expositor)

	var coluna := VBoxContainer.new()
	coluna.add_theme_constant_override("separation", 14)
	_painel_expositor.add_child(coluna)

	var cabecalho := HBoxContainer.new()
	coluna.add_child(cabecalho)
	_titulo_expositor = _novo_rotulo(40, COR_TEXTO)
	_titulo_expositor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cabecalho.add_child(_titulo_expositor)
	var fechar := _novo_botao(fechar_painel)
	fechar.text = " X "
	cabecalho.add_child(fechar)

	_barra_estoque = ProgressBar.new()
	_barra_estoque.custom_minimum_size = Vector2(0, 30)
	_barra_estoque.show_percentage = false
	coluna.add_child(_barra_estoque)

	_info_expositor = _novo_rotulo(26, COR_TEXTO.lightened(0.2))
	coluna.add_child(_info_expositor)

	var botoes := HBoxContainer.new()
	botoes.add_theme_constant_override("separation", 16)
	coluna.add_child(botoes)
	_botao_repor = _novo_botao(func() -> void: _selecionado.repor())
	_botao_ampliar = _novo_botao(func() -> void: _selecionado.ampliar())
	_botao_liberar = _novo_botao(func() -> void: _selecionado.desbloquear())
	for botao in [_botao_repor, _botao_ampliar, _botao_liberar]:
		botao.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		botoes.add_child(botao)


func _criar_aviso(raiz: Control) -> void:
	_aviso = _novo_rotulo(34, Color.WHITE)
	_aviso.add_theme_color_override("font_outline_color", COR_TEXTO)
	_aviso.add_theme_constant_override("outline_size", 10)
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aviso.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 140)
	_aviso.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_aviso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aviso.visible = false
	raiz.add_child(_aviso)


func _novo_rotulo(tamanho_fonte: int, cor: Color) -> Label:
	var rotulo := Label.new()
	rotulo.add_theme_font_size_override("font_size", tamanho_fonte)
	rotulo.add_theme_color_override("font_color", cor)
	return rotulo


func _novo_botao(ao_apertar: Callable) -> Button:
	var botao := Button.new()
	botao.pressed.connect(ao_apertar)
	botao.focus_mode = Control.FOCUS_NONE
	return botao


func _criar_tema() -> Theme:
	var tema := Theme.new()
	tema.default_font_size = 30

	tema.set_stylebox("panel", "PanelContainer", _caixa(COR_PAINEL, 28, 22))

	tema.set_stylebox("normal", "Button", _caixa(COR_DESTAQUE, 20, 16))
	tema.set_stylebox("hover", "Button", _caixa(COR_DESTAQUE.lightened(0.1), 20, 16))
	tema.set_stylebox("pressed", "Button", _caixa(COR_DESTAQUE_ESCURA, 20, 16))
	tema.set_stylebox("disabled", "Button", _caixa(Color(0.8, 0.82, 0.85), 20, 16))
	tema.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	tema.set_color("font_color", "Button", Color.WHITE)
	tema.set_color("font_hover_color", "Button", Color.WHITE)
	tema.set_color("font_pressed_color", "Button", Color.WHITE)
	tema.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.85))

	tema.set_stylebox("background", "ProgressBar", _caixa(Color(0.88, 0.9, 0.92), 14, 0))
	tema.set_stylebox("fill", "ProgressBar", _caixa(COR_VERDE, 14, 0))
	return tema


func _caixa(cor: Color, raio: int, margem: int) -> StyleBoxFlat:
	var caixa := StyleBoxFlat.new()
	caixa.bg_color = cor
	caixa.set_corner_radius_all(raio)
	caixa.content_margin_left = margem * 1.4
	caixa.content_margin_right = margem * 1.4
	caixa.content_margin_top = margem
	caixa.content_margin_bottom = margem
	caixa.anti_aliasing = true
	return caixa


## 1234.5 -> "1.235" (separador de milhar brasileiro).
static func _formatar(valor: float) -> String:
	var texto := str(roundi(valor))
	var negativo := texto.begins_with("-")
	if negativo:
		texto = texto.substr(1)
	var resultado := ""
	while texto.length() > 3:
		resultado = "." + texto.right(3) + resultado
		texto = texto.left(texto.length() - 3)
	return ("-" if negativo else "") + texto + resultado
