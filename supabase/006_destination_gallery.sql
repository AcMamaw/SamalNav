-- ============================================================
-- CREATE DESTINATION GALLERY TABLE
-- Creates a relational table to store multiple gallery images 
-- for each destination, replacing the need for an array column.
-- ============================================================

CREATE TABLE IF NOT EXISTS public.destination_gallery (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    destination_id UUID NOT NULL REFERENCES public.destinations(id) ON DELETE CASCADE,
    image_url TEXT NOT NULL,
    caption TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Add an index for faster lookups when loading a destination's gallery
CREATE INDEX IF NOT EXISTS idx_destination_gallery_destination_id 
ON public.destination_gallery(destination_id);

-- Enable RLS (Row Level Security)
ALTER TABLE public.destination_gallery ENABLE ROW LEVEL SECURITY;

-- Create a policy that allows everyone to view the gallery images
CREATE POLICY "Enable read access for all users" ON public.destination_gallery
    FOR SELECT
    USING (true);

-- (Optional) Migrate existing gallery_urls array data into the new table
-- This takes the text[] array and creates a row for each image.
INSERT INTO public.destination_gallery (destination_id, image_url)
SELECT id AS destination_id, unnest(gallery_urls) AS image_url
FROM public.destinations
WHERE gallery_urls IS NOT NULL AND array_length(gallery_urls, 1) > 0
ON CONFLICT DO NOTHING;
