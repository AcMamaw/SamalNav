-- ============================================================
-- SAMAL ISLAND DESTINATION IMAGE UPDATES (Clean Direct URLs)
-- Matches by destination NAME (guaranteed to match rows)
-- Uses direct image URLs (no HTML redirects)
-- ============================================================

-- 1. Kaputian Beach (Real photo from Wikimedia Commons)
UPDATE destinations
SET image_url = 'https://upload.wikimedia.org/wikipedia/commons/9/91/Kaputian_Beach_001.jpg',
    updated_at = NOW()
WHERE name ILIKE '%Kaputian Beach%';

-- 2. Isla Reta Beach (Talikud Island, Samal)
UPDATE destinations
SET image_url = 'https://upload.wikimedia.org/wikipedia/commons/8/8d/Samal_Island.JPG',
    updated_at = NOW()
WHERE name ILIKE '%Isla Reta Beach%';

-- 3. Canibad Beach (Cove / Cliff diving in Samal)
UPDATE destinations
SET image_url = 'https://upload.wikimedia.org/wikipedia/commons/f/fe/Travel_to_Samal_Island_Philippines.jpg',
    updated_at = NOW()
WHERE name ILIKE '%Canibad Beach%';

-- 4. Paradise Island (Peñaplata, Samal)
UPDATE destinations
SET image_url = 'https://upload.wikimedia.org/wikipedia/commons/5/52/Paradise_Island_Beach.jpg',
    updated_at = NOW()
WHERE name ILIKE '%Paradise Island%';

-- 5. Vanishing Island
UPDATE destinations
SET image_url = 'https://blogger.googleusercontent.com/img/b/R29vZ2xl/AVvXsEjMjE1W_4BUks0wWQTiH3rdutZk_Kir-NJBwtcDZs5zaVW54KlsP7szQrHOcV1A9mXP8goWdHor7Txe19bmpZj7UwIUMjznw05LHJjoYcupY8Ni5n2ZrpzuQrIfaLiRIcecWOcuDZfZEtU/s1600/vanishing2.jpg',
    updated_at = NOW()
WHERE name ILIKE '%Vanishing Island%';

-- 6. Babu Santa Beach
UPDATE destinations
SET image_url = 'https://upload.wikimedia.org/wikipedia/commons/2/2e/Samal_beach_1.jpg',
    updated_at = NOW()
WHERE name ILIKE '%Babu Santa Beach%';

-- 7. Pearl Farm Resort
UPDATE destinations
SET image_url = 'https://upload.wikimedia.org/wikipedia/commons/f/f6/Pearl_Farm_at_Samal_Island%2C_Davao.jpg',
    updated_at = NOW()
WHERE name ILIKE '%Pearl Farm Resort%';

-- 8. Secdea Beach Resort
UPDATE destinations
SET image_url = 'https://dynamic-media-cdn.tripadvisor.com/media/photo-o/11/84/7b/82/secdea-beach-resort.jpg?h=500&s=1&w=900',
    updated_at = NOW()
WHERE name ILIKE '%Secdea Beach Resort%';

-- 9. Cavanico Bella Beach Resort
UPDATE destinations
SET image_url = 'https://dynamic-media-cdn.tripadvisor.com/media/photo-o/0e/96/eb/af/cavanico-il-ma-re-beach.jpg?h=500&s=1&w=900',
    updated_at = NOW()
WHERE name ILIKE '%Cavanico Bella Beach Resort%';

-- 10. Hagimit Falls
UPDATE destinations
SET image_url = 'https://upload.wikimedia.org/wikipedia/commons/a/a2/Hagimit_Falls_001.jpg',
    updated_at = NOW()
WHERE name ILIKE '%Hagimit Falls%';

-- 11. Tagbaobo Falls
UPDATE destinations
SET image_url = 'https://jedblinque15.wordpress.com/wp-content/uploads/2015/09/img_3743.jpg',
    updated_at = NOW()
WHERE name ILIKE '%Tagbaobo Falls%';

-- 12. Mt. Puting Bato
UPDATE destinations
SET image_url = 'https://upload.wikimedia.org/wikipedia/commons/b/b9/Puting_Bato.jpg',
    updated_at = NOW()
WHERE name ILIKE '%Mt. Puting Bato%' OR name ILIKE '%Puting Bato%';

-- 13. Monfort Bat Sanctuary / Cave
UPDATE destinations
SET image_url = 'https://upload.wikimedia.org/wikipedia/commons/1/1c/Monfort_Bat_Cave_Number_One_001.jpg',
    updated_at = NOW()
WHERE name ILIKE '%Monfort Bat%';

-- 14. Punta del Sol Beach Resort
UPDATE destinations
SET image_url = 'https://upload.wikimedia.org/wikipedia/commons/8/82/Punta_Del_Sol_Beach_Resort_Cottage_-_panoramio.jpg',
    updated_at = NOW()
WHERE name ILIKE '%Punta del Sol%';

-- 15. Leticia by the Sea
UPDATE destinations
SET image_url = 'https://davaoportal.com/wp-content/uploads/2013/11/Leticia-by-the-sea-318x500.jpg',
    updated_at = NOW()
WHERE name ILIKE '%Leticia by the Sea%';

-- 16. Hof Gorei Beach Resort
UPDATE destinations
SET image_url = 'https://samalguide.com/wp-content/uploads/2021/03/Hof-Gorei4-1.jpeg',
    updated_at = NOW()
WHERE name ILIKE '%Hof Gorei%';

-- 17. Camp Holiday Resort
UPDATE destinations
SET image_url = 'https://davaoportal.com/wp-content/uploads/2021/03/759803-500x399.jpg',
    updated_at = NOW()
WHERE name ILIKE '%Camp Holiday%';

-- 18. Kaputian Seafront Cottages
UPDATE destinations
SET image_url = 'https://mediaim.expedia.com/destination/2/90b1faadea60f2b839868eef5922910a.jpg',
    updated_at = NOW()
WHERE name ILIKE '%Kaputian Seafront%';

-- 19. Coral Garden
UPDATE destinations
SET image_url = 'https://images.unsplash.com/photo-1546026423-cc4642628d2b?auto=format&fit=crop&w=600&q=80',
    updated_at = NOW()
WHERE name ILIKE '%Coral Garden%';

-- 20. Talikud Island
UPDATE destinations
SET image_url = 'https://ik.imagekit.io/tvlk/xpe-asset/AyJ40ZAo1DOyPyKLZ9c3RGQHTP2oT4ZXW+QmPVVkFQiXFSv42UaHGzSmaSzQ8DO5QIbWPZuF+VkYVRk6gh-Vg4ECbfuQRQ4pHjWJ5Rmbtkk=/2000297407829/Talicud-Island-Hopping---1-Day-Tour-c36915d0-9bbf-4f74-8810-a97e53ed0b93.jpeg?tr=q-60,c-at_max,w-740,h-500&_src=imagekit',
    updated_at = NOW()
WHERE name ILIKE '%Talikud Island%' OR name ILIKE '%Talicud Island%';
