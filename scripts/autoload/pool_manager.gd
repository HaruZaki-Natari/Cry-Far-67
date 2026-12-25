extends Node

var _pools: Dictionary = {}
var _active_counts: Dictionary = {}


func register_pool(pool_name: String, factory: Callable, prewarm_count: int = 0) -> void:
	if not _pools.has(pool_name):
		_pools[pool_name] = {
			"factory": factory,
			"free": [] as Array[Node],
		}
		_active_counts[pool_name] = 0

	var pool: Dictionary = _pools[pool_name]
	var free_list: Array = pool["free"]
	for i in range(prewarm_count):
		var node: Node = factory.call()
		if node != null:
			_deactivate_node(node)
			free_list.append(node)


func acquire(pool_name: String, parent: Node = null) -> Node:
	if not _pools.has(pool_name):
		push_warning("PoolManager: unknown pool '%s'" % pool_name)
		return null

	var pool: Dictionary = _pools[pool_name]
	var free_list: Array = pool["free"]
	var node: Node = null
	if not free_list.is_empty():
		node = free_list.pop_back()
	else:
		var factory: Callable = pool["factory"]
		node = factory.call()

	if node == null:
		return null

	if parent != null and node.get_parent() != parent:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		parent.add_child(node)

	_activate_node(node)
	_active_counts[pool_name] = int(_active_counts.get(pool_name, 0)) + 1
	return node


func release(pool_name: String, node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if not _pools.has(pool_name):
		node.queue_free()
		return

	_deactivate_node(node)
	var pool: Dictionary = _pools[pool_name]
	var free_list: Array = pool["free"]
	if not free_list.has(node):
		free_list.append(node)
	_active_counts[pool_name] = maxi(0, int(_active_counts.get(pool_name, 1)) - 1)


func get_allowed_particle_count(requested: int) -> int:
	var budget: int = int(round(float(Config.BUDGET_MAX_PARTICLES) * Perf.particle_scale))
	return clampi(int(round(float(requested) * Perf.particle_scale)), 0, budget)


func clear_all() -> void:
	for pool_name: String in _pools.keys():
		var free_list: Array = _pools[pool_name]["free"]
		for node in free_list:
			if is_instance_valid(node):
				node.queue_free()
		free_list.clear()
	_pools.clear()
	_active_counts.clear()


func _activate_node(node: Node) -> void:
	node.set_process(true)
	node.set_physics_process(true)
	if node is Node3D:
		(node as Node3D).visible = true
	elif node is CanvasItem:
		(node as CanvasItem).visible = true


func _deactivate_node(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	if node is Node3D:
		(node as Node3D).visible = false
	elif node is CanvasItem:
		(node as CanvasItem).visible = false
