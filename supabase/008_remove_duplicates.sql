-- ============================================================
-- REMOVE DUPLICATE & AMENITY DESTINATIONS
-- Cleans up the destinations table by deleting entries that
-- are just amenities, rooms, or duplicates of a main destination.
-- ============================================================

-- 1. Remove Monfort duplicates (Keep 'Monfort Bat Sanctuary')
DELETE FROM public.destinations 
WHERE name IN ('Monfort Bat Cave', 'Monfort Sunset View deck');

-- 2. Remove Secdea duplicates (Keep 'Secdea Beach Resort')
DELETE FROM public.destinations 
WHERE name = 'Secdea VIP Infinity Pool';

-- 3. Remove Pearl Farm duplicates (Keep 'Pearl Farm Resort')
DELETE FROM public.destinations 
WHERE name = 'Pearl Farm Mandaya Spa & Suite';

-- 4. Remove Kaputian duplicates (Keep 'Kaputian Beach')
DELETE FROM public.destinations 
WHERE name = 'Kaputian Seafront Cottages';

-- 5. Remove Isla Reta duplicates (Keep 'Isla Reta Beach')
DELETE FROM public.destinations 
WHERE name = 'Isla Reta Overnight Cabins';

-- 6. Remove Maxima duplicates (Keep 'Maxima Aquafun')
DELETE FROM public.destinations 
WHERE name = 'Maxima Canopy Walk & Slide';

-- 7. Remove generic rooms/pools (belonging to unnamed/other resorts)
DELETE FROM public.destinations 
WHERE name IN ('Grand Presidential Suite', 'Grand Horizon Pool & Spa');
