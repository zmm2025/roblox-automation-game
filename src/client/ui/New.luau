--!strict
-- Vide's `create` for any class: New "Frame" { ... }. The type Vide gives it only knows some of them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Vide = require(ReplicatedStorage.Packages.Vide)

return (Vide.create :: any) :: (class: string) -> (props: { [any]: any }) -> any
