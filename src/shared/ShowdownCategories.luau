--!strict
local Categories = require(script.Parent.Categories)
local attributes: { Categories.Category } = {}
for _, id in { "strength", "speed", "ability", "iq", "durability" } do
	for _, category in Categories do
		if category.id == id then
			table.insert(attributes, category)
			break
		end
	end
end

return table.freeze(attributes)
