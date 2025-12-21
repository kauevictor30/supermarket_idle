extends CharacterBody3D

# Estados do NPC
enum Estado { ENTRANDO, INDO_PRATELEIRA, COMPRANDO, INDO_CAIXA, SAINDO }
var estado_atual = Estado.ENTRANDO

@export var velocidade: float = 3.0
@export var capacidade_mochila: int = 1 # Se for carrinho, aumente para 5 ou 10
@onready var nav_agent = $NavigationAgent3D

var itens_na_cesta: int = 0
var valor_a_pagar: float = 0.0
var alvo_atual: Node3D = null
var caixa_posicao: Vector3 # Defina isso ao criar o NPC ou busque na cena

func _ready():
	# Ao nascer, procura uma prateleira com estoque
	buscar_prateleira()

func _physics_process(delta):
	if nav_agent.is_navigation_finished():
		_ao_chegar_no_destino()
		return

	var proxima_pos = nav_agent.get_next_path_position()
	var direcao = global_position.direction_to(proxima_pos)
	velocity = direcao * velocidade
	
	# Faz o NPC olhar para onde anda
	if direcao != Vector3.ZERO:
		look_at(global_position + direcao, Vector3.UP)
		
	move_and_slide()

func buscar_prateleira():
	var prateleiras = get_tree().get_nodes_in_group("prateleiras")
	var opcoes_validas = []
	
	for p in prateleiras:
		if p.tem_estoque():
			opcoes_validas.append(p)
	
	if opcoes_validas.size() > 0:
		# Escolhe uma aleatória
		alvo_atual = opcoes_validas.pick_random()
		estado_atual = Estado.INDO_PRATELEIRA
		# Define o destino para o Marker3D da prateleira
		nav_agent.target_position = alvo_atual.ponto_interacao.global_position
	else:
		# Se não tem nada pra comprar, vai embora
		ir_para_caixa()

func _ao_chegar_no_destino():
	match estado_atual:
		Estado.INDO_PRATELEIRA:
			# Lógica de pegar item
			if alvo_atual and alvo_atual.tem_estoque():
				valor_a_pagar += alvo_atual.pegar_item()
				itens_na_cesta += 1
				print("Pegou item! Total na cesta: ", itens_na_cesta)
				
				# Decide se pega mais ou paga
				if itens_na_cesta < capacidade_mochila:
					buscar_prateleira() # Busca outro item
				else:
					ir_para_caixa()
			else:
				buscar_prateleira() # Tenta outra se acabou bem na hora

		Estado.INDO_CAIXA:
			pagar_e_sair()
			
		Estado.SAINDO:
			queue_free() # Destroi o NPC

func ir_para_caixa():
	estado_atual = Estado.INDO_CAIXA
	# Você precisa ter um grupo "caixa" ou passar a posição do caixa
	var caixa = get_tree().get_first_node_in_group("caixa")
	if caixa:
		nav_agent.target_position = caixa.global_position

func pagar_e_sair():
	if valor_a_pagar > 0:
		GameManager.adicionar_dinheiro(valor_a_pagar)
		print("Pagou: ", valor_a_pagar)
	
	estado_atual = Estado.SAINDO
	# Defina um ponto de saída no seu mapa (um Marker3D chamado "Saida")
	var saida = get_tree().get_first_node_in_group("saida")
	if saida:
		nav_agent.target_position = saida.global_position
	else:
		queue_free() # Se não achar saida, some logo
