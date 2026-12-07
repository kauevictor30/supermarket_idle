class_name CapturaTela
extends Node
## Ferramenta de desenvolvimento: tira screenshots do jogo rodando.
##
## Ativado com:  godot --path . -- --capturas
## (precisa de renderização de verdade; no CI usamos Xvfb + OpenGL.)
##
## Deixa o mercado encher de clientes (acelerado) e salva algumas
## imagens em res://capturas/. O CI usa isso para conferir o visual.

const PASTA := "res://capturas/"
const ACELERACAO := 4.0

var _mercado: Mercado


func _init(mercado: Mercado) -> void:
	_mercado = mercado
	name = "CapturaTela"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PASTA))
	GameManager.adicionar_dinheiro(500.0)
	_mercado.expositores()[2].desbloquear()  # deixa um setor liberado e outros bloqueados
	Engine.time_scale = ACELERACAO
	_roteiro()


func _roteiro() -> void:
	await _esperar(40.0)
	Engine.time_scale = 1.0
	await _salvar("1_visao_geral")

	_mercado.hud.selecionar(_mercado.expositores()[0])
	await _salvar("2_painel_expositor")

	_mercado.hud.selecionar(_mercado.expositores()[4])
	await _salvar("3_painel_bloqueado")
	_mercado.hud.fechar_painel()

	_mercado.camera.focar(_mercado.caixa.global_position + Vector3(-1.0, 0, 1.0), 4.0)
	await _salvar("4_zoom_caixa")

	_mercado.camera.focar(Vector3(3.0, 0, 3.0))
	await _salvar("5_zoom_gondolas")
	print("CAPTURAS OK")
	get_tree().quit(0)


func _esperar(segundos_simulados: float) -> void:
	await get_tree().create_timer(segundos_simulados).timeout


func _salvar(nome: String) -> void:
	# Espera dois frames para o que mudou aparecer na tela.
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var imagem := get_viewport().get_texture().get_image()
	imagem.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	imagem.save_jpg(ProjectSettings.globalize_path(PASTA + nome + ".jpg"), 0.8)
	print("[captura] ", nome)
