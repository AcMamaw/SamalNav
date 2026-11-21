-- Update Vanishing Island main image and gallery with real photos
UPDATE destinations
SET 
  image_url = 'https://i0.wp.com/realbreezedavaotours.com/wp-content/uploads/2024/11/Vanishing-Island.jpg?fit=541%2C448&ssl=1',
  gallery_urls = ARRAY[
    'https://i0.wp.com/realbreezedavaotours.com/wp-content/uploads/2024/11/Vanishing-Island.jpg?fit=541%2C448&ssl=1',
    'https://i0.wp.com/realbreezedavaotours.com/wp-content/uploads/2015/07/VanishingIsland.jpg?resize=800%2C560&ssl=1'
  ]
WHERE id = '336ca252-6231-4da9-b5ae-7de3789aefe4';
