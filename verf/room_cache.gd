class_name VerfRoomCache
extends Resource

@export var sig: String = ""
@export var mesh_static: ArrayMesh
@export var mesh_lines: ArrayMesh
@export var surf_class: PackedByteArray
@export var ea: PackedVector3Array
@export var eb: PackedVector3Array
@export var en: PackedVector3Array
@export var es: PackedByteArray
@export var ports: Array = []
@export var cells: PackedVector3Array
@export var spawn: Vector3 = Vector3.ZERO
@export var box_min: Vector3 = Vector3.ZERO
@export var box_max: Vector3 = Vector3.ZERO
@export var info: String = ""
