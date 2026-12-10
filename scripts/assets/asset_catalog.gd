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
,
{
  "id": "ambience.birds_dawn",
  "type": "audio",
  "category": "ambient_outdoor",
  "event": "birds",
  "path": "res://assets/audio/ambience/birds_dawn.ogg",
  "author": "resaural",
  "license": "CC0-1.0",
  "source": "https://freesound.org/people/resaural/sounds/634511/",
  "derivative_source": "https://github.com/euuuuuuan/todak-public/blob/main/CREDITS.md",
  "loop": true,
  "review": "audition_pending"
},
{
  "id": "ambience.kitchen_room",
  "type": "audio",
  "category": "ambient_indoor",
  "event": "room_tone",
  "path": "res://assets/audio/ambience/kitchen_room.ogg",
  "author": "AlexLane",
  "license": "CC0-1.0",
  "source": "https://freesound.org/s/459843/",
  "derivative_source": "https://github.com/euuuuuuan/todak-public/blob/main/CREDITS.md",
  "loop": true,
  "review": "audition_pending"
},
{
  "id": "ambience.city_wet_road",
  "type": "audio",
  "category": "ambient_outdoor",
  "event": "traffic",
  "path": "res://assets/audio/ambience/city_wet_road.ogg",
  "author": "klau78",
  "license": "CC0-1.0",
  "source": "https://freesound.org/people/klau78/sounds/648786/",
  "derivative_source": "https://github.com/euuuuuuan/todak-public/blob/main/CREDITS.md",
  "loop": true,
  "review": "audition_pending"
},
{
  "id": "ambience.rain_soft",
  "type": "audio",
  "category": "weather",
  "event": "rain",
  "path": "res://assets/audio/ambience/rain_soft.ogg",
  "author": "joedeshon",
  "license": "CC0-1.0",
  "source": "https://freesound.org/people/joedeshon/sounds/430765/",
  "derivative_source": "https://github.com/euuuuuuan/todak-public/blob/main/CREDITS.md",
  "loop": true,
  "review": "audition_pending"
}
,
{
  "id": "architecture.door_wood",
  "type": "procedural_model",
  "category": "architecture",
  "event": "door_wood",
  "path": "res://scripts/assets/architecture_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "architecture.door_metal",
  "type": "procedural_model",
  "category": "architecture",
  "event": "door_metal",
  "path": "res://scripts/assets/architecture_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "architecture.door_glass",
  "type": "procedural_model",
  "category": "architecture",
  "event": "door_glass",
  "path": "res://scripts/assets/architecture_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "architecture.window_single",
  "type": "procedural_model",
  "category": "architecture",
  "event": "window_single",
  "path": "res://scripts/assets/architecture_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "architecture.window_double",
  "type": "procedural_model",
  "category": "architecture",
  "event": "window_double",
  "path": "res://scripts/assets/architecture_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "architecture.wall_plaster",
  "type": "procedural_model",
  "category": "architecture",
  "event": "wall_plaster",
  "path": "res://scripts/assets/architecture_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "architecture.wall_concrete",
  "type": "procedural_model",
  "category": "architecture",
  "event": "wall_concrete",
  "path": "res://scripts/assets/architecture_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "architecture.stairs_straight",
  "type": "procedural_model",
  "category": "architecture",
  "event": "stairs_straight",
  "path": "res://scripts/assets/architecture_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "architecture.railing_metal",
  "type": "procedural_model",
  "category": "architecture",
  "event": "railing_metal",
  "path": "res://scripts/assets/architecture_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "architecture.fence_panel",
  "type": "procedural_model",
  "category": "architecture",
  "event": "fence_panel",
  "path": "res://scripts/assets/architecture_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "architecture.roof_flat",
  "type": "procedural_model",
  "category": "architecture",
  "event": "roof_flat",
  "path": "res://scripts/assets/architecture_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "architecture.gate_metal",
  "type": "procedural_model",
  "category": "architecture",
  "event": "gate_metal",
  "path": "res://scripts/assets/architecture_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
}
,
{
  "id": "interior.refrigerator",
  "type": "procedural_model",
  "category": "interior",
  "group": "kitchen",
  "event": "refrigerator",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.oven_range",
  "type": "procedural_model",
  "category": "interior",
  "group": "kitchen",
  "event": "oven_range",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.kitchen_sink",
  "type": "procedural_model",
  "category": "interior",
  "group": "kitchen",
  "event": "kitchen_sink",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.kitchen_island",
  "type": "procedural_model",
  "category": "interior",
  "group": "kitchen",
  "event": "kitchen_island",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.toilet",
  "type": "procedural_model",
  "category": "interior",
  "group": "bathroom",
  "event": "toilet",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.washbasin",
  "type": "procedural_model",
  "category": "interior",
  "group": "bathroom",
  "event": "washbasin",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.bathtub",
  "type": "procedural_model",
  "category": "interior",
  "group": "bathroom",
  "event": "bathtub",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.washing_machine",
  "type": "procedural_model",
  "category": "interior",
  "group": "utility",
  "event": "washing_machine",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.office_desk",
  "type": "procedural_model",
  "category": "interior",
  "group": "office",
  "event": "office_desk",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.office_chair",
  "type": "procedural_model",
  "category": "interior",
  "group": "office",
  "event": "office_chair",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.filing_cabinet",
  "type": "procedural_model",
  "category": "interior",
  "group": "office",
  "event": "filing_cabinet",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.bookshelf",
  "type": "procedural_model",
  "category": "interior",
  "group": "residential",
  "event": "bookshelf",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.wardrobe",
  "type": "procedural_model",
  "category": "interior",
  "group": "residential",
  "event": "wardrobe",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.tv_console",
  "type": "procedural_model",
  "category": "interior",
  "group": "residential",
  "event": "tv_console",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.retail_shelf",
  "type": "procedural_model",
  "category": "interior",
  "group": "commercial",
  "event": "retail_shelf",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.checkout_counter",
  "type": "procedural_model",
  "category": "interior",
  "group": "commercial",
  "event": "checkout_counter",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.storage_rack",
  "type": "procedural_model",
  "category": "interior",
  "group": "industrial",
  "event": "storage_rack",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "interior.wooden_crate",
  "type": "procedural_model",
  "category": "interior",
  "group": "industrial",
  "event": "wooden_crate",
  "path": "res://scripts/assets/interior_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
}
,
{
  "id": "outdoor.tree_broadleaf",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "vegetation",
  "event": "tree_broadleaf",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.tree_pine",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "vegetation",
  "event": "tree_pine",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.tree_palm",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "vegetation",
  "event": "tree_palm",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.shrub",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "vegetation",
  "event": "shrub",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.hedge",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "vegetation",
  "event": "hedge",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.grass_patch",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "vegetation",
  "event": "grass_patch",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.planter",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "garden",
  "event": "planter",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.streetlight",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "street",
  "event": "streetlight",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.park_bench",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "street",
  "event": "park_bench",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.wheelie_bin",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "street",
  "event": "wheelie_bin",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.dumpster",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "street",
  "event": "dumpster",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.bollard",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "street",
  "event": "bollard",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.concrete_barrier",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "street",
  "event": "concrete_barrier",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.wood_pallet",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "industrial",
  "event": "wood_pallet",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.curb",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "terrain",
  "event": "curb",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "outdoor.paving_tile",
  "type": "procedural_model",
  "category": "outdoor",
  "group": "terrain",
  "event": "paving_tile",
  "path": "res://scripts/assets/outdoor_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
}
,
{
  "id": "vehicle.sedan",
  "type": "procedural_model",
  "category": "vehicle",
  "group": "civilian",
  "event": "sedan",
  "path": "res://scripts/assets/vehicle_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "vehicle.hatchback",
  "type": "procedural_model",
  "category": "vehicle",
  "group": "civilian",
  "event": "hatchback",
  "path": "res://scripts/assets/vehicle_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "vehicle.suv",
  "type": "procedural_model",
  "category": "vehicle",
  "group": "civilian",
  "event": "suv",
  "path": "res://scripts/assets/vehicle_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "vehicle.pickup",
  "type": "procedural_model",
  "category": "vehicle",
  "group": "civilian",
  "event": "pickup",
  "path": "res://scripts/assets/vehicle_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "vehicle.police_sedan",
  "type": "procedural_model",
  "category": "vehicle",
  "group": "police",
  "event": "police_sedan",
  "path": "res://scripts/assets/vehicle_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "vehicle.police_suv",
  "type": "procedural_model",
  "category": "vehicle",
  "group": "police",
  "event": "police_suv",
  "path": "res://scripts/assets/vehicle_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "vehicle.cargo_van",
  "type": "procedural_model",
  "category": "vehicle",
  "group": "commercial",
  "event": "cargo_van",
  "path": "res://scripts/assets/vehicle_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "vehicle.delivery_truck",
  "type": "procedural_model",
  "category": "vehicle",
  "group": "commercial",
  "event": "delivery_truck",
  "path": "res://scripts/assets/vehicle_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "vehicle.abandoned_sedan",
  "type": "procedural_model",
  "category": "vehicle",
  "group": "abandoned",
  "event": "abandoned_sedan",
  "path": "res://scripts/assets/vehicle_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
}
,
{
  "id": "character.police_patrol",
  "type": "procedural_model",
  "category": "character",
  "group": "police",
  "event": "police_patrol",
  "path": "res://scripts/assets/character_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "character.police_response",
  "type": "procedural_model",
  "category": "character",
  "group": "police",
  "event": "police_response",
  "path": "res://scripts/assets/character_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "character.police_medic",
  "type": "procedural_model",
  "category": "character",
  "group": "police",
  "event": "police_medic",
  "path": "res://scripts/assets/character_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "character.civilian_casual",
  "type": "procedural_model",
  "category": "character",
  "group": "civilian",
  "event": "civilian_casual",
  "path": "res://scripts/assets/character_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "character.civilian_office",
  "type": "procedural_model",
  "category": "character",
  "group": "civilian",
  "event": "civilian_office",
  "path": "res://scripts/assets/character_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "character.civilian_worker",
  "type": "procedural_model",
  "category": "character",
  "group": "civilian",
  "event": "civilian_worker",
  "path": "res://scripts/assets/character_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "character.civilian_jacket",
  "type": "procedural_model",
  "category": "character",
  "group": "civilian",
  "event": "civilian_jacket",
  "path": "res://scripts/assets/character_models.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "animation.idle",
  "type": "procedural_animation",
  "category": "animation",
  "group": "character_preview",
  "event": "idle",
  "path": "res://scripts/assets/character_animations.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "animation.walk",
  "type": "procedural_animation",
  "category": "animation",
  "group": "character_preview",
  "event": "walk",
  "path": "res://scripts/assets/character_animations.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "animation.jog",
  "type": "procedural_animation",
  "category": "animation",
  "group": "character_preview",
  "event": "jog",
  "path": "res://scripts/assets/character_animations.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "animation.look_around",
  "type": "procedural_animation",
  "category": "animation",
  "group": "character_preview",
  "event": "look_around",
  "path": "res://scripts/assets/character_animations.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "animation.wave",
  "type": "procedural_animation",
  "category": "animation",
  "group": "character_preview",
  "event": "wave",
  "path": "res://scripts/assets/character_animations.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "animation.sit",
  "type": "procedural_animation",
  "category": "animation",
  "group": "character_preview",
  "event": "sit",
  "path": "res://scripts/assets/character_animations.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
}
,
{
  "id": "effect.ambient_dust",
  "type": "procedural_effect",
  "category": "effect",
  "event": "ambient_dust",
  "path": "res://scripts/assets/effect_library.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "effect.dust_puff",
  "type": "procedural_effect",
  "category": "effect",
  "event": "dust_puff",
  "path": "res://scripts/assets/effect_library.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "effect.smoke",
  "type": "procedural_effect",
  "category": "effect",
  "event": "smoke",
  "path": "res://scripts/assets/effect_library.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "effect.glass_debris",
  "type": "procedural_effect",
  "category": "effect",
  "event": "glass_debris",
  "path": "res://scripts/assets/effect_library.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "effect.surface_debris",
  "type": "procedural_effect",
  "category": "effect",
  "event": "surface_debris",
  "path": "res://scripts/assets/effect_library.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "effect.sparks",
  "type": "procedural_effect",
  "category": "effect",
  "event": "sparks",
  "path": "res://scripts/assets/effect_library.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "effect.rain",
  "type": "procedural_effect",
  "category": "effect",
  "event": "rain",
  "path": "res://scripts/assets/effect_library.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "effect.fire",
  "type": "procedural_effect",
  "category": "effect",
  "event": "fire",
  "path": "res://scripts/assets/effect_library.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "effect.water_splash",
  "type": "procedural_effect",
  "category": "effect",
  "event": "water_splash",
  "path": "res://scripts/assets/effect_library.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
},
{
  "id": "effect.emergency_glow",
  "type": "procedural_effect",
  "category": "effect",
  "event": "emergency_glow",
  "path": "res://scripts/assets/effect_library.gd",
  "author": "Shadow Entry",
  "license": "project_original",
  "review": "preview_pending"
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

# Model factory is deliberately independent of the map's physics.
static func build_architecture(id: String) -> Node3D:
	var factory = load("res://scripts/assets/architecture_models.gd")
	return factory.build(id)

static func build_interior(id: String) -> Node3D:
	var factory = load("res://scripts/assets/interior_models.gd")
	return factory.build(id)

static func build_outdoor(id: String, seed_value: int = 1) -> Node3D:
	var factory = load("res://scripts/assets/outdoor_models.gd")
	return factory.build(id, seed_value)

static func build_vehicle(id: String) -> Node3D:
	var factory = load("res://scripts/assets/vehicle_models.gd")
	return factory.build(id)

static func build_character(id: String) -> Node3D:
	var factory = load("res://scripts/assets/character_models.gd")
	var model: Node3D = factory.build(id)
	if model != null:
		var animations = load("res://scripts/assets/character_animations.gd")
		animations.attach_to(model)
	return model

static func build_animation(id: String) -> Animation:
	var factory = load("res://scripts/assets/character_animations.gd")
	return factory.build_clip(id)

static func build_effect(id: String, quality: float = 1.0, outdoors: bool = true) -> Node3D:
	var factory = load("res://scripts/assets/effect_library.gd")
	return factory.build(id, quality, outdoors)
