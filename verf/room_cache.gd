class_name VerfRoomCache
extends Resource

@export var sig: String = ""
@export var mesh_static: ArrayMesh = null
@export var mesh_lines: ArrayMesh = null
@export var surf_class: PackedByteArray = PackedByteArray()
@export var ea: PackedVector3Array = PackedVector3Array()
@export var eb: PackedVector3Array = PackedVector3Array()
@export var en: PackedVector3Array = PackedVector3Array()
@export var es: PackedByteArray = PackedByteArray()
@export var ports: Array = []
@export var cells: PackedVector3Array = PackedVector3Array()
@export var deck_cells: PackedVector3Array = PackedVector3Array()
@export var deck_n: int = 0
@export var spawn: Vector3 = Vector3.ZERO
@export var box_min: Vector3 = Vector3.ZERO
@export var box_max: Vector3 = Vector3.ONE
@export var info: String = ""
