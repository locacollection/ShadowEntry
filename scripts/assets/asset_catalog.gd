extends RefCounted
# Catalog entries are metadata, not preloaded resources.
const ASSETS := [
  {
    "id": "impact-sounds.footstep_wood_000",
    "type": "audio",
    "category": "footsteps",
    "event": "wood",
    "path": "res://assets/audio/kenney/impact-sounds/footstep_wood_000.ogg",
    "author": "Kenney",
    "license": "CC0-1.0",
    "source": "https://kenney.nl/assets/impact-sounds",
    "review": "audition_pending"
  },
  {
    "id": "impact-sounds.footstep_wood_001",
    "type": "audio",
    "category": "footsteps",
    "event": "wood",
    "path": "res://assets/audio/kenney/impact-sounds/footstep_wood_001.ogg",
    "author": "Kenney",
    "license": "CC0-1.0",
    "source": "https://kenney.nl/assets/impact-sounds",
    "review": "audition_pending"
  },
  {
    "id": "impact-sounds.footstep_concrete_000",
    "type": "audio",
    "category": "footsteps",
    "event": "concrete",
    "path": "res://assets/audio/kenney/impact-sounds/footstep_concrete_000.ogg",
    "author": "Kenney",
    "license": "CC0-1.0",
    "source": "https://kenney.nl/assets/impact-sounds",
    "review": "audition_pending"
  },
  {
    "id": "impact-sounds.footstep_concrete_001",
    "type": "audio",
    "category": "footsteps",
    "event": "concrete",
    "path": "res://assets/audio/kenney/impact-sounds/footstep_concrete_001.ogg",
    "author": "Kenney",
    "license": "CC0-1.0",
    "source": "https://kenney.nl/assets/impact-sounds",
    "review": "audition_pending"
  },
  {
    "id": "impact-sounds.footstep_carpet_000",
    "type": "audio",
    "category": "footsteps",
    "event": "carpet",
    "path": "res://assets/audio/kenney/impact-sounds/footstep_carpet_000.ogg",
    "author": "Kenney",
    "license": "CC0-1.0",
    "source": "https://kenney.nl/assets/impact-sounds",
    "review": "audition_pending"
  },
  {
    "id": "impact-sounds.footstep_grass_000",
    "type": "audio",
    "category": "footsteps",
    "event": "grass",
    "path": "res://assets/audio/kenney/impact-sounds/footstep_grass_000.ogg",
    "author": "Kenney",
    "license": "CC0-1.0",
    "source": "https://kenney.nl/assets/impact-sounds",
    "review": "audition_pending"
  },
  {
    "id": "interface-sounds.click_001",
    "type": "audio",
    "category": "interface",
    "event": "click",
    "path": "res://assets/audio/kenney/interface-sounds/click_001.ogg",
    "author": "Kenney",
    "license": "CC0-1.0",
    "source": "https://kenney.nl/assets/interface-sounds",
    "review": "audition_pending"
  },
  {
    "id": "interface-sounds.back_001",
    "type": "audio",
    "category": "interface",
    "event": "back",
    "path": "res://assets/audio/kenney/interface-sounds/back_001.ogg",
    "author": "Kenney",
    "license": "CC0-1.0",
    "source": "https://kenney.nl/assets/interface-sounds",
    "review": "audition_pending"
  },
  {
    "id": "rpg-audio.doorOpen_1",
    "type": "audio",
    "category": "foley",
    "event": "door_open",
    "path": "res://assets/audio/kenney/rpg-audio/doorOpen_1.ogg",
    "author": "Kenney",
    "license": "CC0-1.0",
    "source": "https://kenney.nl/assets/rpg-audio",
    "review": "audition_pending"
  },
  {
    "id": "rpg-audio.doorClose_1",
    "type": "audio",
    "category": "foley",
    "event": "door_close",
    "path": "res://assets/audio/kenney/rpg-audio/doorClose_1.ogg",
    "author": "Kenney",
    "license": "CC0-1.0",
    "source": "https://kenney.nl/assets/rpg-audio",
    "review": "audition_pending"
  },
  {
    "id": "rpg-audio.cloth1",
    "type": "audio",
    "category": "foley",
    "event": "cloth",
    "path": "res://assets/audio/kenney/rpg-audio/cloth1.ogg",
    "author": "Kenney",
    "license": "CC0-1.0",
    "source": "https://kenney.nl/assets/rpg-audio",
    "review": "audition_pending"
  },
  {
    "id": "rpg-audio.beltHandle1",
    "type": "audio",
    "category": "foley",
    "event": "equipment",
    "path": "res://assets/audio/kenney/rpg-audio/beltHandle1.ogg",
    "author": "Kenney",
    "license": "CC0-1.0",
    "source": "https://kenney.nl/assets/rpg-audio",
    "review": "audition_pending"
  },
  {
    "id": "material.american_walnut_veneer.diff",
    "type": "texture",
    "category": "materials",
    "event": "american_walnut_veneer",
    "path": "res://assets/environment/licensed/american_walnut_veneer_diff_1k.jpg",
    "author": "Poly Haven",
    "license": "CC0-1.0",
    "source": "https://polyhaven.com/a/american_walnut_veneer",
    "review": "existing"
  },
  {
    "id": "material.american_walnut_veneer.nor_gl",
    "type": "texture",
    "category": "materials",
    "event": "american_walnut_veneer",
    "path": "res://assets/environment/licensed/american_walnut_veneer_nor_gl_1k.jpg",
    "author": "Poly Haven",
    "license": "CC0-1.0",
    "source": "https://polyhaven.com/a/american_walnut_veneer",
    "review": "existing"
  },
  {
    "id": "material.american_walnut_veneer.rough",
    "type": "texture",
    "category": "materials",
    "event": "american_walnut_veneer",
    "path": "res://assets/environment/licensed/american_walnut_veneer_rough_1k.jpg",
    "author": "Poly Haven",
    "license": "CC0-1.0",
    "source": "https://polyhaven.com/a/american_walnut_veneer",
    "review": "existing"
  },
  {
    "id": "material.book_pattern.col1",
    "type": "texture",
    "category": "materials",
    "event": "book_pattern",
    "path": "res://assets/environment/licensed/book_pattern_col1_1k.jpg",
    "author": "Poly Haven",
    "license": "CC0-1.0",
    "source": "https://polyhaven.com/a/book_pattern",
    "review": "existing"
  },
  {
    "id": "material.book_pattern.nor_gl",
    "type": "texture",
    "category": "materials",
    "event": "book_pattern",
    "path": "res://assets/environment/licensed/book_pattern_nor_gl_1k.jpg",
    "author": "Poly Haven",
    "license": "CC0-1.0",
    "source": "https://polyhaven.com/a/book_pattern",
    "review": "existing"
  },
  {
    "id": "material.book_pattern.rough",
    "type": "texture",
    "category": "materials",
    "event": "book_pattern",
    "path": "res://assets/environment/licensed/book_pattern_rough_1k.jpg",
    "author": "Poly Haven",
    "license": "CC0-1.0",
    "source": "https://polyhaven.com/a/book_pattern",
    "review": "existing"
  },
  {
    "id": "material.dirty_carpet.diff",
    "type": "texture",
    "category": "materials",
    "event": "dirty_carpet",
    "path": "res://assets/environment/licensed/dirty_carpet_diff_1k.jpg",
    "author": "Poly Haven",
    "license": "CC0-1.0",
    "source": "https://polyhaven.com/a/dirty_carpet",
    "review": "existing"
  },
  {
    "id": "material.cotton_jersey.nor_gl",
    "type": "texture",
    "category": "materials",
    "event": "cotton_jersey",
    "path": "res://assets/environment/licensed/cotton_jersey_nor_gl_1k.jpg",
    "author": "Poly Haven",
    "license": "CC0-1.0",
    "source": "https://polyhaven.com/a/cotton_jersey",
    "review": "existing"
  },
  {
    "id": "material.grey_plaster_03.diff",
    "type": "texture",
    "category": "materials",
    "event": "grey_plaster_03",
    "path": "res://assets/environment/licensed/grey_plaster_03_diff_1k.jpg",
    "author": "Poly Haven",
    "license": "CC0-1.0",
    "source": "https://polyhaven.com/a/grey_plaster_03",
    "review": "existing"
  },
  {
    "id": "model.sofa",
    "type": "procedural_model",
    "category": "furniture",
    "event": "sofa",
    "path": "res://scripts/rendering/shared_furniture_scene.gd",
    "author": "Shadow Entry",
    "license": "project_original",
    "review": "existing"
  },
  {
    "id": "model.table",
    "type": "procedural_model",
    "category": "furniture",
    "event": "table",
    "path": "res://scripts/rendering/shared_furniture_scene.gd",
    "author": "Shadow Entry",
    "license": "project_original",
    "review": "existing"
  },
  {
    "id": "model.chair",
    "type": "procedural_model",
    "category": "furniture",
    "event": "chair",
    "path": "res://scripts/rendering/shared_furniture_scene.gd",
    "author": "Shadow Entry",
    "license": "project_original",
    "review": "existing"
  },
  {
    "id": "model.bed",
    "type": "procedural_model",
    "category": "furniture",
    "event": "bed",
    "path": "res://scripts/rendering/shared_furniture_scene.gd",
    "author": "Shadow Entry",
    "license": "project_original",
    "review": "existing"
  },
  {
    "id": "model.cabinet",
    "type": "procedural_model",
    "category": "furniture",
    "event": "cabinet",
    "path": "res://scripts/rendering/shared_furniture_scene.gd",
    "author": "Shadow Entry",
    "license": "project_original",
    "review": "existing"
  },
  {
    "id": "model.counter",
    "type": "procedural_model",
    "category": "furniture",
    "event": "counter",
    "path": "res://scripts/rendering/shared_furniture_scene.gd",
    "author": "Shadow Entry",
    "license": "project_original",
    "review": "existing"
  }
,
{
  "id": "impact-sounds.footstep_carpet_001",
  "type": "audio",
  "category": "footsteps",
  "event": "carpet",
  "path": "res://assets/audio/kenney/impact-sounds/footstep_carpet_001.ogg",
  "author": "Kenney",
  "license": "CC0-1.0",
  "source": "https://kenney.nl/assets/impact-sounds",
  "review": "audition_pending"
},
{
  "id": "impact-sounds.footstep_grass_001",
  "type": "audio",
  "category": "footsteps",
  "event": "grass",
  "path": "res://assets/audio/kenney/impact-sounds/footstep_grass_001.ogg",
  "author": "Kenney",
  "license": "CC0-1.0",
  "source": "https://kenney.nl/assets/impact-sounds",
  "review": "audition_pending"
},
{
  "id": "impact-sounds.impactGlass_medium_000",
  "type": "audio",
  "category": "foley",
  "event": "glass_impact",
  "path": "res://assets/audio/kenney/impact-sounds/impactGlass_medium_000.ogg",
  "author": "Kenney",
  "license": "CC0-1.0",
  "source": "https://kenney.nl/assets/impact-sounds",
  "review": "audition_pending"
},
{
  "id": "rpg-audio.doorOpen_2",
  "type": "audio",
  "category": "foley",
  "event": "door_open",
  "path": "res://assets/audio/kenney/rpg-audio/doorOpen_2.ogg",
  "author": "Kenney",
  "license": "CC0-1.0",
  "source": "https://kenney.nl/assets/rpg-audio",
  "review": "audition_pending"
},
{
  "id": "rpg-audio.doorClose_2",
  "type": "audio",
  "category": "foley",
  "event": "door_close",
  "path": "res://assets/audio/kenney/rpg-audio/doorClose_2.ogg",
  "author": "Kenney",
  "license": "CC0-1.0",
  "source": "https://kenney.nl/assets/rpg-audio",
  "review": "audition_pending"
}
]
static func entries() -> Array:
	return ASSETS.duplicate(true)

static func query(category: String, event: String = "") -> Array:
	var result: Array = []
	for entry in ASSETS:
		if entry["category"] == category and (event.is_empty() or entry["event"] == event):
			result.append(entry.duplicate(true))
	return result

static func audio_stream(category: String, event: String, variant_index: int = 0) -> AudioStream:
	var choices := query(category, event)
	if choices.is_empty():
		return null
	var entry: Dictionary = choices[posmod(variant_index, choices.size())]
	if entry["type"] != "audio":
		return null
	return load(entry["path"]) as AudioStream

static func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	var seen: Dictionary = {}
	for entry in ASSETS:
		var id := String(entry["id"])
		if id.is_empty() or seen.has(id):
			errors.append("Duplicate or empty asset ID: " + id)
		seen[id] = true
		if not ResourceLoader.exists(String(entry["path"])):
			errors.append("Missing asset resource: " + id)
	return errors
