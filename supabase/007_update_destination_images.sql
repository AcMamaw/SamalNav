-- ============================================================
-- UPDATE DESTINATION IMAGES
-- Updates the main container image (image_url) and the gallery
-- images (gallery_urls) for Monfort, Cavanico, and Secdea.
-- ============================================================

-- 1. Monfort Bat Sanctuary (ID: 075a1c56-c4bf-4c05-a38d-2f9d275efd5e)
UPDATE public.destinations
SET 
  image_url = 'https://dynamic-media-cdn.tripadvisor.com/media/photo-o/26/ce/16/f0/i-captured-this-during.jpg?w=1200&h=1200&s=1',
  gallery_urls = ARRAY[
    'https://i0.wp.com/wayph.com/wp-content/uploads/2016/09/Monfort-Bat-Cave-2-2.jpg?resize=800%2C530',
    'https://blogger.googleusercontent.com/img/b/R29vZ2xl/AVvXsEi4yjifjPtm3OcUYOIUxz3EA5BR1iOxK5zSwHhZSWS7TNV_XhmQOxICM3_3NiRgmM-djSCPJTvj7hEBPo9wRfUZPCSegJEBOjGKLytn3v2dG_bTOxy0YtbxaHAgfHGyp6vcvXG3opsqBXam/s1600/DAVAO+DAY+2+(31).JPG',
    'https://d3fphkxyf5o5bm.cloudfront.net/image-resize/format=webp,w=720/QwRY54Li1HMwD7oNfoY2VXJsthPmARE2lBWsvSGq9F'
  ]
WHERE name ILIKE '%Monfort Bat Sanctuary%';

-- 2. Cavanico Bella Beach Resort (ID: 08b882c0-7304-42bc-bfef-7fa00c0fa784)
UPDATE public.destinations
SET 
  image_url = 'https://www.philippinetraveler.com/wp-content/uploads/cavanico-shoreline.jpg',
  gallery_urls = ARRAY[
    'https://popdavao.com/wp-content/uploads/2023/01/swimming-pool.jpg?w=616',
    'https://lookaside.fbsbx.com/lookaside/crawler/media/?media_id=1195671762601076',
    'https://dynamic-media-cdn.tripadvisor.com/media/photo-o/17/29/db/be/img-20190414-224919-largejpg.jpg?w=500&h=-1&s=1'
  ]
WHERE name ILIKE '%Cavanico Bella Beach Resort%';

-- 3. Secdea Beach Resort (ID: 0c1d4136-b2cf-46e1-ad60-32fa15f3397a)
UPDATE public.destinations
SET 
  image_url = 'https://wayph.com/wp-content/uploads/2014/04/Secdea-Beach-REsort-sign.jpg',
  gallery_urls = ARRAY[
    'https://i0.wp.com/samalguide.com/wp-content/uploads/2014/09/Secdea-Beach-Resort-18.jpg?ssl=1',
    'https://i0.wp.com/samalguide.com/wp-content/uploads/2024/01/Secdea-2.jpg?fit=900%2C600&ssl=1',
    'https://leawalkerblog.com/wp-content/uploads/2013/07/img_6882-copy.jpg'
  ]
WHERE name ILIKE '%Secdea Beach Resort%';
 