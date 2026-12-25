# Factories to rebuild

`layerN.json` is everything the simulated player (`tools/balance`, the active one with seed 1) had built after its Recore
by the time it reached the end of layer N: the floors as `SavedLayout.pack` keeps them, and the boosted recipes it had.
`tests/unit/rules/RebuildIncome.spec.luau` builds them again.
