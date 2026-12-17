extends RefCounted
class_name CraftingSystem

## Recipe-driven crafting. Validation and consumption are atomic: a recipe
## either fully succeeds (ingredients removed, outputs added) or changes nothing.

var inventory: InventoryModel
var progression: ProgressionSystem
var gateway: WorldGateway


func _init(inv: InventoryModel, prog: ProgressionSystem, gw: WorldGateway) -> void:
	inventory = inv
	progression = prog
	gateway = gw


func station_available(station: String) -> bool:
	if station == &"none" or station == "":
		return true
	if gateway == null:
		return false
	return gateway.has_station(StringName(station))


func has_ingredients(recipe: CraftingRecipe) -> bool:
	if recipe == null:
		return false
	if progression != null and recipe.required_flag != &"" and not progression.has_flag(recipe.required_flag):
		return false
	for id in recipe.ingredients.keys():
		if not inventory.has_item(StringName(id), int(recipe.ingredients[id])):
			return false
	return true


func can_craft(recipe: CraftingRecipe) -> bool:
	return reason(recipe) == "READY"


# Check all outputs after consumption. A full bag may still have room when
# the last ingredient in a slot is used up. Use the same stacking rules as
# the actual transaction, without emitting changes on the player's inventory.
func _outputs_fit(recipe: CraftingRecipe) -> bool:
	if recipe.outputs.is_empty():
		return false
	var needed := 0
	for id in recipe.outputs:
		var amount := int(recipe.outputs[id])
		if amount <= 0 or not ItemDatabase.has(StringName(id)):
			return false
		needed += ceili(float(amount) / inventory.stack_limit(StringName(id)))
	for area in [inventory.hotbar, inventory.main]:
		for slot in area:
			if inventory.is_empty(slot):
				needed -= 1
				if needed == 0:
					return true
	var trial := InventoryModel.new()
	trial.hotbar = inventory.hotbar.duplicate(true)
	trial.main = inventory.main.duplicate(true)
	return _apply(trial, recipe)


func _apply(target: InventoryModel, recipe: CraftingRecipe) -> bool:
	for id in recipe.ingredients:
		if not target.consume(StringName(id), int(recipe.ingredients[id])):
			return false
	for id in recipe.outputs:
		if target.add_item(StringName(id), int(recipe.outputs[id])) != 0:
			return false
	return true


func craft(recipe: CraftingRecipe) -> bool:
	return can_craft(recipe) and _apply(inventory, recipe)


func available() -> Array[CraftingRecipe]:
	var result: Array[CraftingRecipe] = []
	for recipe in RecipeDatabase.all():
		if can_craft(recipe):
			result.append(recipe)
	return result


func all_recipes() -> Array[CraftingRecipe]:
	return RecipeDatabase.all()


func reason(recipe: CraftingRecipe) -> String:
	if recipe == null:
		return "NO RECIPE"
	if progression != null and recipe.required_flag != &"" and not progression.has_flag(recipe.required_flag):
		return "LOCKED"
	if not has_ingredients(recipe):
		return "MISSING INGREDIENTS"
	if not station_available(recipe.station):
		return "STATION REQUIRED: %s" % recipe.station.to_upper()
	if recipe.outputs.is_empty():
		return "NO OUTPUT"
	if not _outputs_fit(recipe):
		return "INVENTORY FULL"
	return "READY"
