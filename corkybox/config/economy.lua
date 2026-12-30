-- Boutique. Montants entiers. VALEURS D'EXEMPLE à ajuster à votre économie.

Corky.Config.Economy = {
    playerPrice = 100,            -- prix d'un baladeur
    playerPriceByShop = {},       -- prix propre à un disquaire : { [identifiant] = 150 }
    commissionPercent = 0,        -- part retenue sur chaque vente de CD (0 = tout au créateur)
    creationFeePerTrack = 0,      -- frais payés en banque à la publication d'un disque
    restockFeePerUnit = 0,        -- frais de fabrication par exemplaire ajouté à un stock limité
    maxPerLine = 10,              -- exemplaires d'un même article dans un panier
    maxLines = 10,                -- articles différents dans un panier
}
