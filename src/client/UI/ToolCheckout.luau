--!strict
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Tools = require(ReplicatedStorage.Shared.MatchTools)
local ToolCheckout = {}

function ToolCheckout.Available(): boolean
	return Tools.ProductId > 0 and Tools.UniverseId == game.GameId and not RunService:IsStudio()
end

function ToolCheckout.Prompt(): string?
	if not ToolCheckout.Available() then
		return "Robux checkout is unavailable here."
	end
	local ok = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, Players.LocalPlayer, Tools.ProductId)
	return if ok then nil else "Could not open Roblox checkout."
end

return ToolCheckout
