;; A file's symbols: its blocks by their names (an NPC, a saber, a
;; vehicle, a siege group), weapons.dat's and items.dat's by their first
;; key's value (weapontype, ammo, itemname), and the groups in a block.
(source_file (block name: (_) @name) @symbol.class)
(source_file (block . (pair key: (_) . value: (_) @name)) @symbol.class)
(block (block name: (_) @name) @symbol.property)
