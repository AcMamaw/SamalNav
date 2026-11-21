-- ============================================================
-- FIX DESTINATION CATEGORIES
-- Syncs the `category` text column with the actual category name
-- from the `categories` table via `category_id`.
-- Also fixes a few obviously wrong category_ids.
-- ============================================================

-- ── Step 1: Fix wrong category_ids first ──────────────────────

-- Hagimit Falls should be Waterfall, not Nature Park
UPDATE destinations
SET category_id = '3c67c5d6-f7c2-42b4-83a1-3e99e63cbea9'  -- Waterfall
WHERE id = '2ca37f5c-88d9-4d08-b3ee-1fb227573f93';

-- Maxima Aquafun should be Nature Park, not Resort
UPDATE destinations
SET category_id = '723e79d2-4a38-4939-9f89-ac29c1c3d358'  -- Nature Park
WHERE id = 'e58ee445-65f0-4521-a4f9-24fc8f7cb4fe';

-- Maxima Canopy Walk & Slide should be Nature Park, not Resort
UPDATE destinations
SET category_id = '723e79d2-4a38-4939-9f89-ac29c1c3d358'  -- Nature Park
WHERE id = '72637455-bc96-44af-9905-d99e7d3df73e';

-- Secdea VIP Infinity Pool → Resort (not Hotel)
UPDATE destinations
SET category_id = '37d3728c-c000-4a4e-9b65-51c5a2150ae9'  -- Resort
WHERE id = '57bb90b7-af53-4a2f-b368-c3600d88b7ce';

-- Grand Horizon Pool & Spa → Resort (not Hotel)
UPDATE destinations
SET category_id = '37d3728c-c000-4a4e-9b65-51c5a2150ae9'  -- Resort
WHERE id = 'd74f26ad-ea6c-48c9-a567-fb5291f61a1e';


-- ── Step 2: Sync ALL category text from category_id ───────────

UPDATE destinations d
SET category = c.name
FROM categories c
WHERE d.category_id = c.id
  AND (d.category IS DISTINCT FROM c.name);


-- ── Step 3: Verify the results ────────────────────────────────
-- Run this SELECT to check:
-- SELECT name, category, category_id FROM destinations ORDER BY category, name;
