extends Button

@export var artwork: Sprite2D

func _has_point(point: Vector2) -> bool:
	return artwork != null and artwork.is_pixel_opaque(artwork.get_transform().affine_inverse() * point)
