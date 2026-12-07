@tool
class_name ConstrutorLoja
extends Node3D
## Monta a "casca" do mercado por código: piso, paredes, cercas, calçada e porta.
##
## Por que por código? São ~100 peças repetitivas. Posicionar uma a uma
## no editor é lento e fácil de errar. Aqui o layout vem de poucas
## constantes, e mudar o tamanho da loja é trocar um número.
##
## Com @tool o script também roda DENTRO do editor, então você vê a loja
## montada na viewport sem dar Play. Os nós gerados não têm "owner",
## por isso não são salvos no .tscn (são recriados sempre).
##
## Os móveis interativos (gôndolas, caixa...) NÃO ficam aqui: eles estão
## na cena mercado.tscn para você arrastar livremente no editor.

const MODELOS := "res://models/kenney_mini-market/Models/GLB format/"
const PISO := preload(MODELOS + "floor.glb")
const PAREDE := preload(MODELOS + "wall.glb")
const PAREDE_JANELA := preload(MODELOS + "wall-window.glb")
const PAREDE_CANTO := preload(MODELOS + "wall-corner.glb")
const COLUNA := preload(MODELOS + "column.glb")
const CERCA := preload(MODELOS + "fence.glb")
const PORTA := preload(MODELOS + "fence-door-rotate.glb")
const RETORNO_GARRAFAS := preload(MODELOS + "bottle-return.glb")

## Interior da loja em células: x 0..LARGURA-1, z 0..PROFUNDIDADE-1.
const LARGURA := 8
const PROFUNDIDADE := 7
## Grade total de navegação (inclui a calçada do lado de fora).
const TAMANHO_GRADE := Vector2i(10, 11)
## A cerca da frente fica na linha z = PROFUNDIDADE; a da direita em x = LARGURA.
const CELULA_PORTA := Vector2i(6, PROFUNDIDADE)
const CELULA_ENTRADA_RUA := Vector2i(0, 9)
const CELULA_SAIDA_RUA := Vector2i(9, 9)
## Posições das paredes que levam janela (x no fundo, z na lateral).
const JANELAS_FUNDO := [3]
const JANELAS_LATERAL := [1, 4]
## Decoração fixa que também bloqueia a passagem.
const CELULA_RETORNO_GARRAFAS := Vector2i(4, 0)

const DISTANCIA_ABRIR_PORTA := 1.4
## Tom das "casas escuras" do xadrez do piso (multiplica a textura).
const COR_PISO_ESCURO := Color(0.86, 0.84, 0.98)

var _anim_porta: AnimationPlayer
var _porta_aberta := false


func _ready() -> void:
	_construir()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or _anim_porta == null:
		return
	var alguem_perto := false
	var centro_porta := Grade.centro_de(CELULA_PORTA)
	for cliente: Node3D in get_tree().get_nodes_in_group("clientes"):
		if cliente.global_position.distance_to(centro_porta) < DISTANCIA_ABRIR_PORTA:
			alguem_perto = true
			break
	if alguem_perto != _porta_aberta:
		_porta_aberta = alguem_perto
		_anim_porta.play("open" if _porta_aberta else "close")


## Células onde ninguém pode andar (cercas). Usado pelo Mercado.
func celulas_bloqueadas() -> Array[Vector2i]:
	var bloqueadas: Array[Vector2i] = []
	for x in range(0, LARGURA + 1):
		var celula := Vector2i(x, PROFUNDIDADE)
		if celula != CELULA_PORTA:
			bloqueadas.append(celula)
	for z in range(0, PROFUNDIDADE):
		bloqueadas.append(Vector2i(LARGURA, z))
	bloqueadas.append(CELULA_RETORNO_GARRAFAS)
	return bloqueadas


func _construir() -> void:
	var antigo := get_node_or_null("_Gerado")
	if antigo:
		remove_child(antigo)
		antigo.queue_free()
	var raiz := Node3D.new()
	raiz.name = "_Gerado"
	add_child(raiz)

	_construir_piso(raiz)
	_construir_calcada(raiz)
	_construir_paredes(raiz)
	_construir_cercas(raiz)


func _construir_piso(raiz: Node3D) -> void:
	# MultiMesh = 1 draw call para vários ladrilhos. No celular isso faz diferença.
	# Usamos dois: um para as casas claras e outro (tingido) para as escuras do xadrez.
	var modelo := PISO.instantiate()
	var malha_original: MeshInstance3D = modelo.find_children("*", "MeshInstance3D", true, false)[0]
	var malha := malha_original.mesh
	var material_escuro: StandardMaterial3D = malha_original.get_active_material(0).duplicate()
	material_escuro.albedo_color = COR_PISO_ESCURO
	modelo.free()

	var casas: Array[Array] = [[], []]
	for x in range(LARGURA + 1):
		for z in range(PROFUNDIDADE + 1):
			casas[(x + z) % 2].append(Grade.centro_de(Vector2i(x, z)))
	raiz.add_child(_criar_multimesh("PisoClaro", malha, casas[0], null))
	raiz.add_child(_criar_multimesh("PisoEscuro", malha, casas[1], material_escuro))


func _criar_multimesh(nome: String, malha: Mesh, posicoes: Array, material: Material) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = malha
	multimesh.instance_count = posicoes.size()
	for i in posicoes.size():
		multimesh.set_instance_transform(i, Transform3D(Basis(), posicoes[i]))
	var instancia := MultiMeshInstance3D.new()
	instancia.name = nome
	instancia.multimesh = multimesh
	instancia.material_override = material
	return instancia


func _construir_calcada(raiz: Node3D) -> void:
	var calcada := MeshInstance3D.new()
	calcada.name = "Calcada"
	var plano := PlaneMesh.new()
	plano.size = Vector2(TAMANHO_GRADE.x + 8, 3.6)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.78, 0.8, 0.84)
	plano.material = material
	calcada.mesh = plano
	calcada.position = Vector3(TAMANHO_GRADE.x * 0.5, -0.005, PROFUNDIDADE + 2.6)
	raiz.add_child(calcada)

	var meio_fio := MeshInstance3D.new()
	meio_fio.name = "MeioFio"
	var caixa := BoxMesh.new()
	caixa.size = Vector3(TAMANHO_GRADE.x + 8, 0.06, 0.15)
	var material_meio_fio := StandardMaterial3D.new()
	material_meio_fio.albedo_color = Color(0.62, 0.64, 0.69)
	caixa.material = material_meio_fio
	meio_fio.mesh = caixa
	meio_fio.position = Vector3(TAMANHO_GRADE.x * 0.5, 0.03, PROFUNDIDADE + 4.4)
	raiz.add_child(meio_fio)


func _construir_paredes(raiz: Node3D) -> void:
	# Só as paredes do FUNDO e da ESQUERDA: as da frente taparia a visão
	# da câmera isométrica, então a frente e a direita são cercas baixas.
	for x in range(LARGURA):
		var cena := PAREDE_JANELA if x in JANELAS_FUNDO else PAREDE
		_colocar(raiz, cena, Vector3(x + 0.5, 0, 0), 0.0)
	for z in range(PROFUNDIDADE):
		var cena := PAREDE_JANELA if z in JANELAS_LATERAL else PAREDE
		_colocar(raiz, cena, Vector3(0, 0, z + 0.5), 90.0)
	_colocar(raiz, PAREDE_CANTO, Vector3.ZERO, 0.0)
	_colocar(raiz, COLUNA, Vector3(LARGURA + 0.5, 0, 0), 0.0).scale = Vector3(0.6, 1, 0.6)
	_colocar(raiz, COLUNA, Vector3(0, 0, PROFUNDIDADE + 0.5), 0.0).scale = Vector3(0.6, 1, 0.6)
	_colocar(raiz, RETORNO_GARRAFAS, Grade.centro_de(CELULA_RETORNO_GARRAFAS) + Vector3(0, 0, -0.1), 0.0)


func _construir_cercas(raiz: Node3D) -> void:
	# Cada peça de cerca tem 0,5 m; a porta tem 1 m.
	var linha_frente := PROFUNDIDADE + 0.5
	var linha_direita := LARGURA + 0.5
	var x := 0.5
	while x <= linha_direita + 0.001:
		var dentro_da_porta := x > CELULA_PORTA.x + 0.001 and x < CELULA_PORTA.x + 1.0 + 0.001
		if not dentro_da_porta:
			_colocar(raiz, CERCA, Vector3(x, 0, linha_frente), 0.0)
		x += 0.5
	var z := 0.0
	while z < linha_frente - 0.001:
		_colocar(raiz, CERCA, Vector3(linha_direita, 0, z), 90.0)
		z += 0.5

	var porta := _colocar(raiz, PORTA, Grade.centro_de(CELULA_PORTA), 0.0)
	var players := porta.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim_porta = players[0]


func _colocar(raiz: Node3D, cena: PackedScene, posicao: Vector3, graus_y: float) -> Node3D:
	var no: Node3D = cena.instantiate()
	no.position = posicao
	no.rotation_degrees.y = graus_y
	raiz.add_child(no)
	return no
