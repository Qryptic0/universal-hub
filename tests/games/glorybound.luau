-- Just enough for the hub to see that the game has loaded
local RS, LP = game:GetService("ReplicatedStorage"), game:GetService("Players").LocalPlayer
LP:SetAttribute("DataLoaded", true)
local controllers = make("Folder", "Controllers", make("Folder", "PlayerScripts", LP))
make("ModuleScript", "CombatController", controllers)
make("ModuleScript", "RetryQueueS1", controllers)
make("ModuleScript", "Kits", make("Folder", "Defs", make("Folder", "Shared", RS)))
make("Folder", "GameState", RS)
