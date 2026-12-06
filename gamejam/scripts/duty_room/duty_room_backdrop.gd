extends Control

signal character_returned

enum Pose { UPRIGHT, RESTING, RELAXED }

const Assets = preload("res://scripts/core/asset_provider.gd")
const ART_PATH := "res://assets/sprites/ui/duty_room/"
const CURRENT_PSD_RIG_PATH := "res://assets/rig/"
const CURRENT_PSD_SIZE := Vector2(1040, 720)
const CURRENT_PSD_FRAME_ORIGIN := Vector2(66, 53)
const PsdRoomArt := preload("res://scripts/psd_room_art.gd")
const WINDOW := Rect2(0, 0, 1075, 959)
const WINDOW_INTERIOR := Rect2(13, 11, 1049, 919)
const POSE_ART_KEYS := {
	Pose.UPRIGHT: "duty_room_pose_normal",
	Pose.RESTING: "duty_room_pose_resting",
	Pose.RELAXED: "duty_room_pose_pen",
}
const ABSENT_ART_KEY := "duty_room_pose_absent"
const HEAD_PIVOT := Vector2(798, 375)
const ACTOR_BASE := Vector2(814, 788)
const ARROW_TARGETS := {
	"phone": {"pos": Vector2(108, 294), "rot": 0.0},
	"door": {"pos": Vector2(395, 325), "rot": 0.0},
	"book": {"pos": Vector2(248, 558), "rot": -PI * 0.5},
	"papers": {"pos": Vector2(248, 558), "rot": -PI * 0.5},
	"bulb": {"pos": Vector2(886, 62), "rot": PI},
	"shop": {"pos": Vector2(886, 152), "rot": PI},
	"character": {"pos": Vector2(468, 235), "rot": PI},
}


static func get_arrow_target_transform(target_key: String) -> Dictionary:
	var cleaned := target_key.strip_edges().to_lower()
	if ARROW_TARGETS.has(cleaned):
		return ARROW_TARGETS[cleaned]
	return {}
const DIGIT_PATHS: Array[String] = [
	"7 1 29 1 33 5 28 8 8 8 4 5",
	"30 10 34 7 35 11 32 28 28 33 26 29",
	"27 37 31 34 32 38 29 55 25 59 23 55",
	"4 58 22 58 26 62 22 65 3 65 0 62",
	"2 37 6 34 9 38 6 55 2 59 -1 55",
	"6 11 10 8 12 11 9 28 5 33 2 29",
	"10 30 26 30 30 34 26 37 8 37 4 34",
]

var motion_enabled: bool = true
var story_round: int = 1
var character_absent: bool = false
var mood: String = "neutral"
var idle_time: float = 0.0
var use_current_psd_backdrop := false
var lamp_glow: TextureRect
var _textures: Dictionary[String, Texture2D] = {}
var _paths: Dictionary[String, PackedVector2Array] = {}
var _pose_art: Texture2D
var _fallback_layers: Array[Node2D] = []
var _actor: Node2D
var _pet: Node2D


func _ready() -> void:
	if use_current_psd_backdrop:
		_build_current_psd_layers()
		set_process(false)
		return
	for layer_name: String in ["room_background", "attendant", "hat_pet", "counter", "glass_reflection",
			"right_control_panel", "digital_clock", "light_bulb_on", "pet_action", "poke_action", "phone"]:
		_textures[layer_name] = Assets.load_texture(ART_PATH + layer_name + ".png")
	for art_key: String in POSE_ART_KEYS.values() + [ABSENT_ART_KEY]:
		_textures[art_key] = Assets.load_texture(ART_PATH + art_key + ".png")
	_layer("RoomInterior", _draw_room)
	_layer("Chair", _draw_chair)
	_actor = _layer("Attendant", _draw_actor_layer)
	_pet = _layer("HatPet", _draw_pet_layer)
	_layer("CounterAndGlass", _draw_glass)
	_layer("WindowFrame", _draw_frame, false)
	set_character_absent(character_absent)


func _build_current_psd_layers() -> void:
	size = CURRENT_PSD_SIZE
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE
	var layers := PsdRoomArt.new()
	layers.name = "CurrentPsdLayers"
	layers.size = CURRENT_PSD_SIZE
	layers.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(layers)

	var carriage := Node2D.new()
	carriage.name = "Carriage"
	layers.add_child(carriage)

	_current_psd_sprite(carriage, "wall")

	var seat := Node2D.new()
	seat.name = "Seat"
	carriage.add_child(seat)
	_current_psd_sprite(seat, "chair")

	var desk := Node2D.new()
	desk.name = "Desk"
	carriage.add_child(desk)
	_current_psd_sprite(desk, "desk")

	_current_psd_sprite(carriage, "22")
	_current_psd_sprite(carriage, "papers")

	var receiver := Node2D.new()
	receiver.name = "Receiver"
	carriage.add_child(receiver)
	_current_psd_phone(receiver, "36", Vector2(-42, 150))
	_current_psd_phone(receiver, "37", Vector2(-56, 136))

	_current_psd_sprite(carriage, "post")

	var overlays := Control.new()
	overlays.name = "PsdLightAndGrade"
	overlays.size = CURRENT_PSD_SIZE
	overlays.mouse_filter = MOUSE_FILTER_IGNORE
	layers.add_child(overlays)

	lamp_glow = layers.paint(overlays, "B38")
	lamp_glow.name = "LampGlow"
	layers.blend(lamp_glow, "dodge")

	var grade := layers.paint(overlays, "B85")
	grade.name = "PsdColorGrade"


func _current_psd_sprite(parent: Node, id: String) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = "Psd_" + id
	sprite.centered = false
	sprite.texture = load(CURRENT_PSD_RIG_PATH + id + ".png") as Texture2D
	sprite.position = -CURRENT_PSD_FRAME_ORIGIN
	parent.add_child(sprite)
	return sprite


func _current_psd_phone(parent: Node, id: String, offset: Vector2) -> TextureRect:
	var piece := TextureRect.new()
	piece.name = "Psd_" + id
	piece.texture = load(CURRENT_PSD_RIG_PATH + id + ".png") as Texture2D
	piece.position = offset
	piece.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(piece)
	return piece


func _layer(node_name: String, painter: Callable, fallback_only: bool = true) -> Node2D:
	var layer := Node2D.new()
	layer.name = node_name
	layer.draw.connect(func() -> void:
		if not fallback_only or _pose_art == null:
			painter.call(layer))
	if fallback_only:
		_fallback_layers.append(layer)
	add_child(layer)
	return layer


func set_story_round(round_idx: int) -> void:
	story_round = maxi(1, round_idx)
	if _actor != null:
		_update_pose_art()
		_actor.queue_redraw()
		_pet.queue_redraw()


func set_character_absent(absent: bool) -> void:
	var returning := character_absent and not absent
	character_absent = absent
	if _actor != null:
		_actor.visible = not absent
		_pet.visible = not absent
		_update_pose_art()
		if returning:
			character_returned.emit()


func set_mood(value: String) -> void:
	mood = value
	_actor.queue_redraw()


func _update_pose_art() -> void:
	var key: String = ABSENT_ART_KEY if character_absent else POSE_ART_KEYS[get_pose()]
	var texture: Texture2D = _textures[key]
	if _pose_art == texture:
		return
	var had_pose_art := _pose_art != null
	_pose_art = texture
	queue_redraw()
	if had_pose_art != (_pose_art != null):
		for layer: Node2D in _fallback_layers:
			layer.queue_redraw()
		set_process(_pose_art == null)


func _draw() -> void:
	if _pose_art == null:
		return
	var image_size := _pose_art.get_size()
	var scale_factor := maxf(WINDOW_INTERIOR.size.x / image_size.x, WINDOW_INTERIOR.size.y / image_size.y)
	var source_size := WINDOW_INTERIOR.size / scale_factor
	# Keep the cap on the right inside the frame in the pen pose.
	var source_offset := (image_size - source_size) * Vector2(0.75, 0.5)
	draw_texture_rect_region(_pose_art, WINDOW_INTERIOR, Rect2(source_offset, source_size))


func _process(delta: float) -> void:
	if motion_enabled:
		idle_time += delta
	elif idle_time != 0.0:
		idle_time = 0.0
	else:
		return
	var breath := sin(idle_time * 2.0)
	var stretch := Vector2(1.0, 1.0 + breath * 0.003)
	var offset := ACTOR_BASE * (Vector2.ONE - stretch)
	_actor.position = offset
	_actor.scale = stretch
	_pet.position = offset + Vector2(0, breath * 3.5)
	_pet.scale = stretch


func _draw_room(layer: CanvasItem) -> void:
	layer.draw_rect(WINDOW, Color("#171b18"))
	if _texture(layer, "room_background", WINDOW):
		return
	_gradient(layer, Rect2(13, 16, 1049, 915), Color("#e5d7b1"), Color("#908b72"))
	_shape(layer, "13 16 345 16 556 204 534 885 13 929", "#aaa38a")
	_shape(layer, "210 28 558 172 1047 28 1058 67 559 249 209 96", "#e9d8ad")
	_shape(layer, "258 16 1027 16 545 179", "#d0c3a5")
	_shape(layer, "534 204 563 224 555 889 518 897", "#8e866f")
	_shape(layer, "550 209 1038 45 1057 66 565 245 553 865 543 859", "#f7e6ba63")

	# Door, jamb, and latch on the back wall.
	_shape(layer, "240 93 475 174 498 197 499 863 198 874 206 123", "#8d846d")
	_shape(layer, "250 109 470 189 482 211 480 841 211 852 221 135", "#b8ad92", "#d7c8a8", 6.0)
	_shape(layer, "245 154 459 217 455 785 227 799", "#b2a88d")
	_shape(layer, "237 149 456 209 463 223 248 168 233 792 219 806", "#cec2a5")
	_shape(layer, "385 525 406 524 408 570 388 573", "#8d846e", "#a79a7d")
	_shape(layer, "344 538 391 529 401 532 401 542 351 549 340 545", "#ded0ab", "#94846c")
	layer.draw_circle(Vector2(397, 555), 3.0, Color("#665e52"), true, -1.0, true)

	# Shelving recedes toward the right-hand corner.
	_shape(layer, "734 246 1025 164 1047 173 1047 632 721 705", "#665c4942")
	_shape(layer, "716 241 1022 154 1040 160 737 257", "#ebdbb1")
	_shape(layer, "737 257 1040 160 1040 183 737 278", "#988b71")
	_shape(layer, "716 432 1030 346 1042 357 740 450", "#d4c4a3")
	_shape(layer, "740 450 1042 357 1042 382 739 471", "#766d58")
	_shape(layer, "736 279 749 275 743 651 725 663", "#a49679")
	_shape(layer, "1009 177 1024 171 1025 587 1011 601", "#a59578")
	_shape(layer, "901 360 965 338 989 344 993 376 923 398 899 389", "#8c8b71")
	_shape(layer, "923 365 989 344 993 375 924 398", "#b4af91")
	_shape(layer, "777 399 785 346 812 338 814 387", "#6c7565")
	_shape(layer, "817 387 820 328 840 324 844 377", "#939981")

	# Diffuse light through the upper right window.
	_light_band(layer, "941 16 1040 16 625 208 163 800 81 794 529 166", Color("#fff3cb61"))
	_light_band(layer, "868 16 963 16 554 178 295 664 216 708 459 151", Color("#fff5d53a"))
	_light_band(layer, "816 16 918 16 545 159 255 467 212 487 472 137", Color("#fff6d94e"))
	_light_band(layer, "1000 63 1060 45 922 325 580 795 520 802 848 336", Color("#fff6d944"))

	# Equipment partly occludes the left edge of the window.
	_shape(layer, "13 187 83 240 120 287 124 598 102 673 63 717 13 735", "#262927", "#252623", 5.0)
	_shape(layer, "49 221 88 253 109 290 113 594 95 654 67 682 79 611 72 292", "#52544c", "#767669")
	_shape(layer, "26 204 55 239 72 292 78 607 66 683 40 709 45 639 42 277", "#393b35")
	_stroke(layer, "88 269 101 304 103 566 91 620", "#a4a08c", 2.0)
	for row: int in range(6):
		var y := 314.0 + 13.0 * row
		layer.draw_line(Vector2(27, y), Vector2(45, y + 3), Color("#242523"), 3.0, true)

	var grain := RandomNumberGenerator.new()
	grain.seed = 7401
	for _dot: int in range(1150):
		var point := Vector2(grain.randf_range(14, 1060), grain.randf_range(18, 927))
		layer.draw_line(point, point + Vector2(grain.randf_range(1, 5), 0), Color(1, 0.95, 0.77, grain.randf_range(0.015, 0.066)), 1.0)


func get_pose() -> Pose:
	if story_round <= 2:
		return Pose.UPRIGHT
	if story_round == 3:
		return Pose.RESTING
	return Pose.RELAXED


func _draw_actor_layer(layer: CanvasItem) -> void:
	match get_pose():
		Pose.UPRIGHT:
			if not _texture(layer, "attendant", Rect2(548, 150, 474, 672)):
				_draw_attendant(layer)
		Pose.RESTING:
			_draw_resting_attendant(layer)
		Pose.RELAXED:
			_draw_relaxed_attendant(layer)


func _draw_pet_layer(layer: CanvasItem) -> void:
	layer.draw_set_transform_matrix(_head_transform())
	if not _texture(layer, "hat_pet", Rect2(758, 106, 177, 116)):
		_draw_pet(layer, Vector2(843, 217))
	layer.draw_set_transform(Vector2.ZERO)


func _head_transform() -> Transform2D:
	var pose := Transform2D.IDENTITY
	match get_pose():
		Pose.UPRIGHT:
			return pose
		Pose.RESTING:
			pose = Transform2D(-0.68, Vector2(0.76, 0.76), 0, Vector2(774, 611))
		Pose.RELAXED:
			pose = Transform2D(0.15, Vector2(0.96, 0.96), 0, Vector2(829, 414))
	pose.origin -= pose.basis_xform(HEAD_PIVOT)
	return pose


func _draw_chair(layer: CanvasItem) -> void:
	_shape(layer, "814 500 869 464 936 466 986 487 1005 517 1012 565 1005 619 970 765 958 822 717 827 726 705", "#514b41", "#34332e", 5)
	_shape(layer, "823 509 872 477 931 479 977 494 993 521 996 575 971 694 954 772 775 776", "#817467", "#9a8872", 4)


func _draw_attendant(layer: CanvasItem) -> void:
	_shape(layer, "725 495 751 446 823 433 864 453 882 475 930 491 969 515 991 548 992 585 971 659 953 735 924 784 843 797 732 775 650 737 623 679 615 637 638 576 672 534", "#416c68", "#273a39", 6)
	_shape(layer, "866 474 916 492 965 524 985 553 985 582 965 639 937 656 901 628 922 572 904 529 851 507", "#578780")
	_shape(layer, "649 571 685 536 737 512 713 546 686 582 665 638 636 659 620 637", "#84a89a")
	_shape(layer, "657 580 687 547 730 523 705 553 680 563 657 609 631 634", "#b2bea3")
	_shape(layer, "687 649 715 680 815 699 936 676 949 699 922 763 843 790 745 766 661 728 638 697", "#315550")
	_shape(layer, "625 639 659 621 698 635 713 670 684 707 641 701 618 676", "#6b9587", "#324844", 4)
	_shape(layer, "927 555 947 587 955 619 985 594 970 644 954 663 921 665 898 646", "#4b7770", "#304744", 3.5)
	_shape(layer, "817 550 865 554 862 568 812 564", "#30514f", "#2d4543", 2)
	_stroke(layer, "821 555 854 558", "#8a9f8d", 2)
	_draw_head(layer)
	_draw_folded_arms(layer)


func _draw_head(layer: CanvasItem) -> void:
	# Neck, face and the long sides of the fringe.
	_shape(layer, "746 430 854 395 867 457 853 493 815 514 762 527 739 509", "#a0a58c", "#3b4038", 4)
	_shape(layer, "748 431 828 430 847 450 828 468 767 481 751 501 740 491", "#747e6b")
	_shape(layer, "658 312 684 259 742 243 842 245 920 279 956 319 965 380 943 445 907 469 874 476 838 445 774 460 725 448 668 493 653 459 647 401", "#515952", "#2d3332", 5)
	_shape(layer, "690 283 710 276 706 333 693 385 675 465 669 477 660 447 658 398 670 337", "#a3a38e")
	_shape(layer, "696 315 729 274 782 268 843 278 889 311 898 351 890 397 862 432 817 457 785 462 755 450 717 423 699 393 693 363", "#c5c5a6", "#3e4940", 4.5)
	_shape(layer, "699 355 730 343 787 333 845 344 880 326 886 352 876 373 847 358 797 352 746 361 706 377", "#a8ae94")
	_shape(layer, "895 350 913 350 930 367 926 388 913 403 887 413", "#b9bfa4", "#495149", 3)
	_stroke(layer, "917 366 922 378 911 390", "#848a73", 2.5)
	_shape(layer, "677 314 699 270 735 250 791 247 849 258 903 285 908 309 881 332 862 352 815 337 772 335 729 344 696 356 684 375 686 351", "#6c7269", "#383f3c", 4.5)
	_shape(layer, "692 311 718 271 754 262 815 264 855 275 872 292 858 325 816 323 767 330 729 331 704 342 695 350", "#8b8e7c")
	_stroke(layer, "700 333 721 282 739 275", "#b0af95", 3.0)
	_shape(layer, "904 306 943 319 947 371 932 437 891 458 861 465 873 425 881 377", "#626b62", "#39423e", 4)
	_shape(layer, "910 334 931 335 923 383 911 439 895 450 879 454 889 414", "#7c8171")
	_stroke(layer, "929 341 915 416 902 443", "#454e46", 2.5)
	if mood == "amused":
		_stroke(layer, "775 400 783 405 791 406 800 401", "#4f544a", 3.5)
	elif mood == "alert":
		_shape(layer, "776 404 781 397 792 397 800 403 794 408 783 408", "#555a4d")
	else:
		_stroke(layer, "774 404 784 401 797 402", "#4f544a", 3.5)

	# Uniform cap, curved brim and stitching.
	_shape(layer, "671 255 699 205 740 168 789 146 849 142 891 159 928 187 955 224 977 268 984 300 976 330 954 354 930 349 909 324 867 300 808 282 739 276 697 288 663 281", "#545f56", "#282f2c", 5.5)
	_shape(layer, "701 218 728 185 765 162 800 153 846 154 904 178 939 210 960 247 928 232 878 216 820 204 764 205", "#788273")
	_shape(layer, "729 187 765 162 795 153 786 164 752 187 733 206 712 216", "#b6b293")
	_shape(layer, "676 248 707 214 759 206 816 209 874 220 932 242 965 267 974 288 976 312 959 327 939 299 894 273 835 252 779 244 719 252 684 267", "#456964", "#354944", 3.5)
	_stroke(layer, "710 231 760 222 820 225 875 237 931 258 961 279", "#8ca08a", 3.0)
	_shape(layer, "681 217 726 218 778 230 842 251 885 269 921 294 937 317 924 328 892 314 854 298 795 283 737 283 702 300 680 307 653 290 635 270 637 247 654 226", "#606b63", "#333c38", 5.0)
	_shape(layer, "642 248 659 229 687 223 727 226 771 236 808 248 759 242 713 239 672 243 651 266 655 282 643 270", "#a6ae98")
	_stroke(layer, "664 231 698 226 725 231 770 242 822 259", "#d0ccb0", 3)
	_stroke(layer, "656 281 678 299 708 288", "#424c46", 3)


func _draw_folded_arms(layer: CanvasItem) -> void:
	# Open collar and folded arms.
	_shape(layer, "724 485 744 460 782 468 768 510 735 554 720 534", "#416f6b", "#304743", 4)
	_shape(layer, "742 465 754 466 741 513 725 539 724 522", "#b3c8a9")
	_shape(layer, "839 468 869 451 881 480 867 499 812 512 772 545 784 514 809 493", "#598985", "#35524d", 4)
	_stroke(layer, "857 479 832 493 802 501 778 526", "#a9bfa7", 2.5)
	_shape(layer, "660 661 692 652 734 673 780 691 832 700 901 682 930 685 935 707 917 744 886 777 854 788 812 777 749 752 681 723 654 700", "#999f85", "#4d5f54", 4)
	_shape(layer, "693 693 742 718 806 739 859 749 900 731 928 709 913 743 883 776 854 780 810 770 736 741", "#828e76")
	_shape(layer, "611 694 627 660 667 649 703 668 743 668 825 645 856 622 876 582 912 576 928 584 928 600 920 611 923 620 916 631 909 634 911 645 898 657 878 658 850 680 799 705 738 722 681 749 644 766 618 747 607 718", "#acb39a", "#4c5e51", 4.5)
	_shape(layer, "626 705 664 686 716 684 773 671 830 651 854 627 875 591 900 584 915 584 904 593 889 600 877 629 850 660 802 684 733 704 679 730 639 745 620 732", "#d1d4b5")
	_shape(layer, "629 639 649 632 673 644 688 660 673 669 655 671 639 686 620 674 618 656", "#b7bfa7", "#445a4f", 3.8)
	_stroke(layer, "627 653 646 643 662 649", "#d4d5b6", 3.0)


func _draw_resting_attendant(layer: CanvasItem) -> void:
	# Curved back, with both forearms across the counter.
	_shape(layer, "720 692 769 636 807 590 851 563 903 545 942 555 970 585 985 627 980 695 948 751 886 779 742 774 683 741", "#416c68", "#273a39", 6)
	_shape(layer, "817 596 856 571 905 554 939 563 962 586 966 613 925 596 878 596 839 614 797 645", "#719587")
	_stroke(layer, "940 589 955 621 951 659 930 691", "#395b54", 4.0)
	_shape(layer, "866 663 913 672 951 685 957 710 943 732 895 735 850 725 801 725 766 713 764 696 787 684 821 694", "#999f85", "#4d5f54", 4.0)
	layer.draw_set_transform_matrix(_head_transform())
	_draw_head(layer)
	layer.draw_set_transform(Vector2.ZERO)
	_shape(layer, "727 677 766 669 803 679 821 695 867 703 893 719 883 742 827 750 782 740 728 740 682 727 666 706 677 690 703 689", "#acb39a", "#4c5e51", 4.5)
	_stroke(layer, "681 704 719 697 748 689 772 689 795 700 823 714 864 722", "#d1d4b5", 4.0)
	_stroke(layer, "877 725 852 729 834 724", "#788a75", 2.5)


func _draw_relaxed_attendant(layer: CanvasItem) -> void:
	# Lowered shoulder, one hand on the desk and a pen in the other.
	_shape(layer, "728 557 758 507 827 491 891 496 935 509 975 553 993 605 979 689 942 753 886 786 757 778 680 743 655 709 661 647 688 601", "#416c68", "#273a39", 6)
	_shape(layer, "701 611 738 560 770 542 799 528 835 526 798 562 770 581 726 645 688 665", "#719587")
	_shape(layer, "916 530 949 550 972 588 984 632 970 687 944 706 915 686 924 640 900 578", "#578780", "#304744", 4.0)
	layer.draw_set_transform_matrix(_head_transform())
	_draw_head(layer)
	layer.draw_set_transform(Vector2.ZERO)
	_stroke(layer, "764 532 785 555 814 563 843 551", "#a9bfa7", 3.0)
	_shape(layer, "664 681 694 657 718 674 731 698 769 704 803 697 831 708 835 725 815 741 776 748 729 746 688 738 660 718", "#acb39a", "#4c5e51", 4.5)
	_stroke(layer, "677 699 705 690 726 713 762 723 793 719 819 716", "#d1d4b5", 3.0)
	_shape(layer, "926 669 943 693 930 715 907 716 883 696 859 666 838 645 815 632 812 611 825 598 852 605 873 622 897 655 916 673", "#acb39a", "#4c5e51", 4.5)
	_stroke(layer, "828 607 855 620 880 648 899 672 927 696", "#d1d4b5", 3.0)
	_stroke(layer, "785 646 863 590", "#283c39", 6.5)
	_stroke(layer, "789 641 853 595", "#8ba8a2", 2.0)
	_shape(layer, "785 643 791 650 779 653", "#c9bea0")
	_shape(layer, "821 613 834 608 848 611 856 620 846 626 835 621 824 626 815 623", "#c5c8aa", "#667968", 2.4)


func _draw_pet(layer: CanvasItem, center: Vector2) -> void:
	_oval(layer, center + Vector2(-4, -9), Vector2(82, 19), Color("#242e2b60"))
	_shape(layer, "765 182 777 157 799 144 814 123 832 112 849 113 862 107 882 112 906 123 922 138 933 157 930 173 919 186 895 194 874 196 853 206 834 204 827 196 822 183 803 184 790 195 775 194", "#dce0ce", "#3b4540", 4.0)
	_shape(layer, "780 173 789 159 805 153 822 133 837 122 851 123 865 117 882 122 907 133 918 145 914 154 887 157 872 171 854 185 841 192 833 182 828 171 812 173 793 184 782 184", "#f7f5e8")
	_shape(layer, "882 181 891 170 913 164 928 159 929 174 915 185 892 190", "#9caaa0")
	_stroke(layer, "790 168 795 169 800 166", "#596661", 2.4)
	_stroke(layer, "812 159 816 160 820 156", "#596661", 2.4)
	_stroke(layer, "804 169 808 170 812 167", "#97867c", 1.8)


func _draw_glass(layer: CanvasItem) -> void:
	if not _texture(layer, "counter", WINDOW):
		_shape(layer, "13 709 1059 699 1059 899 1008 930 13 930", "#35594f6e")
		_gradient(layer, Rect2(13, 775, 1047, 154), Color("#345b5263"), Color("#2d4d42e3"))
		_shape(layer, "13 777 1060 765 1060 775 13 788", "#90ae9333")
		_shape(layer, "82 716 107 704 145 704 245 717 304 732 316 744 309 758 250 762 136 751 83 751 72 742", "#557265", "#3a574e", 3)
		_shape(layer, "90 719 113 710 145 711 242 725 291 737 307 744 271 746 221 740 124 729 82 741", "#788c74")
		_shape(layer, "84 750 137 746 252 757 313 753 326 768 314 778 258 789 159 781 85 785 65 777", "#49695b", "#3e6053", 3)
		_stroke(layer, "87 758 155 753 249 766 297 765", "#88a08a58", 2)
		_shape(layer, "24 829 178 823 321 806 338 810 270 829 110 853 24 854", "#2b504555")
	if not _texture(layer, "glass_reflection", WINDOW):
		_shape(layer, "183 16 231 16 87 351 13 467 13 383", "#f6f4c91c")
		_shape(layer, "258 16 269 16 118 378 13 548 13 529", "#f6f4cc20")
		_shape(layer, "1040 16 1061 16 1061 103 877 354 439 929 386 929 850 318", "#ffffdc0e")
		_stroke(layer, "22 42 22 854", "#d4ddba28", 2)
		_stroke(layer, "31 911 808 911", "#b6d7b31f", 2)


func _draw_frame(layer: CanvasItem) -> void:
	_shape(layer, "0 0 1075 0 1075 17 0 26", "#151a19")
	_shape(layer, "0 20 14 20 14 934 0 934", "#151a19")
	_shape(layer, "1062 15 1075 15 1075 959 0 959 0 927 1008 921 1062 881", "#151a19")
	_stroke(layer, "16 18 1056 11", "#48514a", 1.5)
	_stroke(layer, "14 939 1008 932 1064 895", "#45514b", 2.0)


func draw_clock(layer: CanvasItem) -> void:
	if not _texture(layer, "digital_clock", Rect2(0, 0, 190, 92)):
		_shape(layer, "24 1 187 5 180 20 166 87 147 92 3 86 0 72 15 14", "#353a35", "#252a26", 2.5)
		_shape(layer, "28 9 178 12 160 77 146 84 10 78 9 70", "#282d28", "#5f6355", 1.6)
	for digit: int in range(4):
		var offset := Vector2(17 + digit * 36 + (13 if digit >= 2 else 0), 15)
		for part: int in range(DIGIT_PATHS.size()):
			var polygon := _points(DIGIT_PATHS[part]).duplicate()
			for index: int in range(polygon.size()):
				polygon[index] = Vector2(polygon[index].x, polygon[index].y * 0.9) + offset
			var color := Color("#434c3c") if part == DIGIT_PATHS.size() - 1 else Color("#cbd4a9")
			layer.draw_colored_polygon(polygon, color)
	var colon := Color("#cbd4a9")
	layer.draw_circle(Vector2(95, 36), 2.7, colon, true, -1, true)
	layer.draw_circle(Vector2(92, 56), 2.7, colon, true, -1, true)


func draw_panel(layer: CanvasItem) -> void:
	var panel := Rect2(0, 0, 248, 959)
	if _texture(layer, "right_control_panel", panel):
		return
	_gradient(layer, panel, Color("#4c453b"), Color("#2b2d28"))
	_shape(layer, "0 0 248 0 248 69 165 5 0 5", "#252723")
	_shape(layer, "0 0 14 0 14 949 248 949 248 959 0 959", "#1c211e")
	_stroke(layer, "17 19 17 691", "#645e4f", 2)
	_stroke(layer, "228 78 228 673", "#79706266", 2)
	_stroke(layer, "19 272 229 272", "#262923", 2)
	_stroke(layer, "19 274 229 274", "#7f74584a", 1)
	for y: float in [32.0, 290.0, 690.0, 931.0]:
		layer.draw_circle(Vector2(32, y), 5.5, Color("#292c26"), true, -1, true)
		layer.draw_arc(Vector2(32, y), 4.3, 0.2, 2.4, 12, Color("#a299766e"), 1.2, true)
		layer.draw_line(Vector2(29, y + 1), Vector2(35, y - 1), Color("#171a17"), 1.4, true)


func draw_bulb(layer: CanvasItem, hint_glow: float) -> void:
	for radius: int in range(64, 26, -4):
		layer.draw_circle(Vector2(64, 61), radius, Color(1, 0.94, 0.69, 0.035 + 0.06 * hint_glow), true, -1, true)
	if _texture(layer, "light_bulb_on", Rect2(0, 0, 128, 144)):
		return
	var tint := "#fff9dc"
	_shape(layer, "43 100 43 90 37 79 28 69 25 54 29 39 39 27 51 20 65 18 79 21 92 29 101 42 104 55 101 69 92 80 85 91 84 100", tint, "#292a26", 3.5)
	_stroke(layer, "48 105 79 105", tint, 5)
	_stroke(layer, "50 113 77 113", tint, 4.5)
	_shape(layer, "53 120 74 120 70 127 57 127", tint)


func draw_switch(layer: CanvasItem, active: bool) -> void:
	_shape(layer, "6 8 138 8 146 17 146 53 138 60 9 60 1 53 1 16", "#252825", "#171a17", 3)
	_gradient(layer, Rect2(10, 15, 126, 38), Color("#44463f"), Color("#30352f"))
	for y: float in [22.0, 29.0, 36.0, 43.0]:
		layer.draw_line(Vector2(18, y), Vector2(128, y), Color("#171c19a0"), 1.5, true)
	layer.draw_circle(Vector2(115, 34), 5, Color("#f3d69a"), true, -1, true)
	if active:
		_stroke(layer, "8 10 138 10 144 17 144 51 137 58 8 58 3 52 3 17 8 10", "#a0ac8d", 2)


func draw_arrow(layer: CanvasItem, active: bool) -> void:
	var fill := "#d9e7de" if active else "#809593"
	_shape(layer, "44 9 51 10 53 18 53 55 49 62 42 62 8 38 6 32 10 27", fill, "#eee9d7", 2.5)
	_stroke(layer, "46 17 15 33 46 54", "#596e70", 2.5)


func draw_hand(layer: CanvasItem, with_marks: bool) -> void:
	if _texture(layer, "poke_action" if with_marks else "pet_action", Rect2(0, 0, 144, 102)):
		return
	_shape(layer, "40 51 30 38 27 24 29 17 36 15 43 21 54 37 63 45 69 36 77 37 83 42 91 41 97 45 100 50 108 51 114 60 117 74 112 84 98 89 80 88 65 81 55 73 50 64", "#7892a0", "#334749", 4)
	_shape(layer, "28 25 30 17 36 15 43 21 54 37 63 45 58 54 50 53 40 46 33 36", "#e2ece5", "#8b9d9d", 2)
	_shape(layer, "69 49 75 42 81 50 88 46 95 54 101 52 110 62 111 71 102 76 83 73 67 65", "#a2b9bf")
	_stroke(layer, "59 57 65 59 75 68 85 69", "#536f7d", 2.8)
	_stroke(layer, "81 50 90 58 98 61", "#657f8c", 2.0)
	if with_marks:
		_stroke(layer, "14 9 21 14", "#eef5e6", 3.5)
		_stroke(layer, "11 25 20 24", "#eef5e6", 3.5)
		_stroke(layer, "12 40 22 35", "#eef5e6", 3.5)


func draw_phone(layer: CanvasItem, active: bool) -> void:
	if _texture(layer, "phone", Rect2(0, 0, 228, 232)):
		return
	_shape(layer, "10 3 195 3 225 29 225 209 204 229 13 229 3 218 3 23",
		"#514f42" if active else "#383b32", "#171d19", 4)
	_stroke(layer, "13 21 20 13 193 13 213 32 213 199 198 215 22 215", "#746d57", 2)
	var tilt := 0.032 * sin(idle_time * 4.5) * pow(0.5 + 0.5 * cos(idle_time * 2.1), 6)
	var center := Vector2(112, 118)
	layer.draw_set_transform(center - center.rotated(tilt), tilt)
	_shape(layer, "85 65 103 57 116 62 128 81 126 92 116 100 100 102 91 96 86 106 90 125 100 143 113 155 124 151 129 142 144 139 164 153 168 165 161 184 149 189 127 186 107 175 88 157 74 136 66 113 65 94 72 77", "#dedfc9", "#232d27", 5.0)
	_shape(layer, "78 77 101 63 112 66 120 80 112 84 99 81 87 90 79 103 82 126 91 145 103 161 92 152 77 130 71 111 72 92", "#f7f4dc")
	_shape(layer, "115 163 128 155 137 145 147 146 161 156 160 165 148 161 140 167 129 172", "#f6f4dc")
	_stroke(layer, "84 143 97 160 114 174 135 183 150 181", "#9da998", 3.5)
	layer.draw_set_transform(Vector2.ZERO)
	var ring := "#f3eaca" if active else "#bebba3"
	_stroke(layer, "142 58 145 40", ring, 5.5)
	_stroke(layer, "155 67 167 50", ring, 5.5)
	_stroke(layer, "167 76 185 64", ring, 5.5)


# PNG replacements use the same framing as their procedural layers.
func _texture(layer: CanvasItem, key: String, bounds: Rect2) -> bool:
	var texture: Texture2D = _textures[key]
	if texture == null:
		return false
	layer.draw_texture_rect(texture, bounds, false)
	return true


func _points(coordinates: String) -> PackedVector2Array:
	if not _paths.has(coordinates):
		var values := coordinates.split_floats(" ", false)
		var polygon := PackedVector2Array()
		for i: int in range(0, values.size(), 2):
			polygon.append(Vector2(values[i], values[i + 1]))
		_paths[coordinates] = polygon
	return _paths[coordinates]


func _shape(layer: CanvasItem, coordinates: String, fill: String, edge: String = "", width: float = 2.0) -> void:
	var polygon := _points(coordinates)
	layer.draw_colored_polygon(polygon, Color.html(fill))
	if not edge.is_empty():
		var outline := polygon.duplicate()
		outline.append(polygon[0])
		layer.draw_polyline(outline, Color.html(edge), width, true)


func _stroke(layer: CanvasItem, coordinates: String, ink: String, width: float) -> void:
	layer.draw_polyline(_points(coordinates), Color.html(ink), width, true)


func _oval(layer: CanvasItem, center: Vector2, radii: Vector2, ink: Color) -> void:
	var outline := PackedVector2Array()
	for step: int in range(32):
		outline.append(center + Vector2.from_angle(TAU * step / 32.0) * radii)
	layer.draw_colored_polygon(outline, ink)


func _gradient(layer: CanvasItem, rect: Rect2, top: Color, bottom: Color) -> void:
	layer.draw_polygon(PackedVector2Array([
		rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)
	]), PackedColorArray([top, top, bottom, bottom]))


func _light_band(layer: CanvasItem, coordinates: String, color: Color) -> void:
	var path := _points(coordinates)
	var weights: Array[float] = [0.0, 0.42, 0.88, 1.0, 0.88, 0.42, 0.0]
	for strip: int in range(weights.size() - 1):
		var start := float(strip) / (weights.size() - 1)
		var end := float(strip + 1) / (weights.size() - 1)
		var left := Color(color, color.a * weights[strip])
		var right := Color(color, color.a * weights[strip + 1])
		layer.draw_polygon(PackedVector2Array([
			path[0].lerp(path[1], start), path[0].lerp(path[1], end),
			path[5].lerp(path[2], end), path[4].lerp(path[3], end),
			path[4].lerp(path[3], start), path[5].lerp(path[2], start),
		]), PackedColorArray([left, right, right, Color(right, right.a * 0.18),
			Color(left, left.a * 0.18), left]))
