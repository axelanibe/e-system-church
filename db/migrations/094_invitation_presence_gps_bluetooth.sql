-- Migration 094, invitation présence GPS et Bluetooth, 19 décembre 2026.
-- Base main 5313bb8. Numéro 094 réservé, 092 et 093 en lots parallèles.
-- Invitation seulement, jamais pointage automatique.
-- Le QR signé reste la seule preuve de présence membre.
-- Coordonnées église déjà présentes depuis la migration 091.
-- Aucune coordonnée membre stockée, aucune donnée réelle touchée.
-- Idempotente.

-- Balise entrée pilote, une par église, réglée au bureau.
-- UUID iBeacon, majeur facultatif, seuil RSSI en dBm.
-- Mineur libre, non stocké, plusieurs balises même majeur acceptées.
ALTER TABLE churches ADD COLUMN IF NOT EXISTS balise_uuid TEXT
    CHECK (balise_uuid IS NULL OR balise_uuid ~
        '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
ALTER TABLE churches ADD COLUMN IF NOT EXISTS balise_majeur INTEGER
    CHECK (balise_majeur IS NULL OR balise_majeur BETWEEN 0 AND 65535);
ALTER TABLE churches ADD COLUMN IF NOT EXISTS balise_seuil_rssi INTEGER
    NOT NULL DEFAULT -75
    CHECK (balise_seuil_rssi BETWEEN -100 AND -30);
