class_name TrackNode
extends RefCounted
## Titik pertemuan rel. Node dengan 3 ruas adalah wesel.

var pos := Vector3.ZERO
var edges: Array[TrackEdge] = []
var switch_index := 0  # 0 = jalur lurus, 1 = jalur belok (hanya dipakai di wesel)
