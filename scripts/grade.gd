@tool
class_name Grade
## Utilitário (só funções estáticas) para converter entre o mundo 3D
## e a grade de navegação. Cada célula tem 1 x 1 metro no plano XZ:
## a célula (x, z) cobre de x..x+1 e z..z+1, com centro em (x+0.5, z+0.5).


static func celula_de(posicao: Vector3) -> Vector2i:
	return Vector2i(floori(posicao.x), floori(posicao.z))


static func centro_de(celula: Vector2i) -> Vector3:
	return Vector3(celula.x + 0.5, 0.0, celula.y + 0.5)


## Células cobertas por um retângulo de `tamanho` (em células) centrado
## na origem de `transformacao`. Funciona mesmo com rotação, porque
## transformamos os 4 cantos e pegamos a caixa que os envolve.
static func celulas_ocupadas(transformacao: Transform3D, tamanho: Vector2i) -> Array[Vector2i]:
	var meio := Vector3(tamanho.x, 0.0, tamanho.y) * 0.5
	var minimo := Vector3.INF
	var maximo := -Vector3.INF
	for canto: Vector3 in [Vector3(-meio.x, 0, -meio.z), Vector3(meio.x, 0, -meio.z),
			Vector3(-meio.x, 0, meio.z), Vector3(meio.x, 0, meio.z)]:
		var p := transformacao * canto
		minimo = minimo.min(p)
		maximo = maximo.max(p)
	var celulas: Array[Vector2i] = []
	for x in range(floori(minimo.x + 0.01), ceili(maximo.x - 0.01)):
		for z in range(floori(minimo.z + 0.01), ceili(maximo.z - 0.01)):
			celulas.append(Vector2i(x, z))
	return celulas
