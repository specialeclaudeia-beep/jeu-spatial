# Vaisseau v28 : 4 vrais moteurs ronds sur les ailes

Fait à partir de la v27 (`vaisseau_v28.blend`, Blender 5.3, script `modeliser_v28.py`). Seuls les moteurs des ailes changent.
Cockpit, droïde, masses et points des tuyères identiques à la v27.

## Pourquoi
En v27, chaque aile portait une moitié de moteur : ailes fermées, deux moitiés faisaient un moteur rond ;
ailes ouvertes, chaque moteur se coupait en deux (demande de Gwenaël, 12/12/2026 : « ses 4 moteurs qui sont coupés en deux »).

## Ce qui change dans le modèle
- `Aile_*` : la demi-nacelle (263 faces) est remplacée par un moteur entier (la moitié + son miroir), poussé de
  0,65 m vers l'extérieur de l'aile (rayon 0,645 m) et posé sur un mât (couleur de la coque).
  Ailes fermées : deux moteurs l'un sur l'autre de chaque côté, qui ne se touchent pas.
- `Lueur_moteur_aile_*` : disque entier au centre du nouveau moteur. `Panache_moteur_aile_*` : cône entier, déplacé de 0,65 m.
- Ailes ouvertes, bas des moteurs du bas à 1,67 m sous l'axe du vaisseau (les bouts d'ailes restent plus bas : 2,27 m).
  Ailes fermées : 1,30 m (roues : 1,60 m).

## Physique
Inchangée : `Point_moteur_*` (points de poussée), `Masse_reacteur_*`, masses et inertie restent ceux de la v27.
Les quatre moteurs sont décalés de la même façon (haut vers le haut, bas vers le bas) : à poussées égales,
aucun couple en plus.
