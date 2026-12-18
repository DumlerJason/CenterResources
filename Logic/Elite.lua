local ADDON, ns = ...

-- Elite pips (2.18.0): which pip a unit gets from its classification.
--   "gold"   = elite, worldboss      (the gold dragon)
--   "silver" = rareelite             (the silver dragon)
--   nil      = everything else, including plain "rare" (not elite) and an unreadable / secret classification
local Logic = ns.Logic
local KIND = { elite = "gold", worldboss = "gold", rareelite = "silver" }

function Logic.EliteKind(unit)
    local c = ns.API.Unit.Classification(unit)
    return c and KIND[c] or nil
end
