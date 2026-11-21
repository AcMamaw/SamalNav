-- ═══════════════════════════════════════════════════════════════════
-- SamalNav — Seed: Sample Dashboard Data
-- Uses the CORRECT tables: reservations, payments, reviews
-- (NOT the old duplicates: bookings, transactions, establishment_reviews)
-- Replace emails with your actual Supabase Auth test users
-- ═══════════════════════════════════════════════════════════════════

DO $$
DECLARE
  v_establishment_owner UUID;
  v_tourist1 UUID;
  v_tourist2 UUID;
  v_establishment_id UUID;
  v_dest_id UUID;
  v_res1 UUID;
  v_res2 UUID;
BEGIN
  SELECT id INTO v_establishment_owner FROM profiles WHERE email = 'owner@resort.com' LIMIT 1;
  SELECT id INTO v_tourist1 FROM profiles WHERE email = 'maria@email.com' LIMIT 1;
  SELECT id INTO v_tourist2 FROM profiles WHERE email = 'james@email.com' LIMIT 1;

  IF v_establishment_owner IS NULL THEN
    RAISE NOTICE 'Skip seed: create owner@resort.com user first';
    RETURN;
  END IF;

  -- Create establishment
  INSERT INTO establishments (owner_id, name, address, lat, lng, category, contact_phone, is_verified)
  VALUES (v_establishment_owner, 'Pearl Farm Resort', 'Kaputian, Samal', 7.0050, 125.7271, 'Resort', '+639171234567', true)
  ON CONFLICT (owner_id) DO UPDATE SET name = EXCLUDED.name
  RETURNING id INTO v_establishment_id;

  SELECT id INTO v_dest_id FROM destinations WHERE name = 'Pearl Farm Resort' LIMIT 1;

  -- Tourist 1: confirmed reservation + paid payment + 5-star review
  IF v_tourist1 IS NOT NULL THEN
    INSERT INTO reservations (tourist_id, establishment_id, destination_id, eta, pax_count, reservation_status, service_name)
    VALUES (v_tourist1, v_establishment_id, v_dest_id, now() + interval '12 minutes', 3, 'confirmed', 'Day Tour — 3 guests')
    RETURNING id INTO v_res1;

    INSERT INTO payments (reservation_id, tourist_id, establishment_id, amount, payment_method, status, paid_at)
    VALUES (v_res1, v_tourist1, v_establishment_id, 4500.00, 'gcash', 'paid', now());

    INSERT INTO reviews (tourist_id, destination_id, establishment_id, stars, review_text)
    VALUES (v_tourist1, v_dest_id, v_establishment_id, 5, 'Ang ganda ng lugar! Sobrang linis at friendly ang staff.');
  END IF;

  -- Tourist 2: pending reservation + pending payment + 4-star review
  IF v_tourist2 IS NOT NULL THEN
    INSERT INTO reservations (tourist_id, establishment_id, destination_id, eta, pax_count, reservation_status, service_name)
    VALUES (v_tourist2, v_establishment_id, v_dest_id, now() + interval '28 minutes', 2, 'pending', 'Resort Cottage — 2 nights')
    RETURNING id INTO v_res2;

    INSERT INTO payments (reservation_id, tourist_id, establishment_id, amount, payment_method, status)
    VALUES (v_res2, v_tourist2, v_establishment_id, 2800.00, 'gcash', 'pending');

    INSERT INTO reviews (tourist_id, destination_id, establishment_id, stars, review_text)
    VALUES (v_tourist2, v_dest_id, v_establishment_id, 4, 'Great experience overall. Food could be better.');
  END IF;

  -- Seed audit logs
  INSERT INTO audit_logs (actor_id, role, action, action_type, description)
  SELECT id, role, 'LOGIN', 'LOGIN', role || ' signed in to SamalNav'
  FROM profiles WHERE role IN ('establishment','administrator','super_admin') LIMIT 5;

  -- Seed a sample event
  INSERT INTO events (title, description, event_date, category, posted_by)
  SELECT
    'Samal Island Tourism Week',
    'Join us for a week-long celebration of Samal Island culture, food, and adventure!',
    now() + interval '14 days',
    'festival',
    p.id
  FROM profiles p
  WHERE p.role IN ('administrator','super_admin')
    AND NOT EXISTS (SELECT 1 FROM events WHERE title = 'Samal Island Tourism Week')
  LIMIT 1;

  -- Seed pending verification
  INSERT INTO location_verifications (name, address, lat, lng, category, submitted_by, status)
  SELECT 'Secdea Beach Resort', 'Babak, Samal', 7.1772, 125.7264, 'Resort', p.id, 'pending'
  FROM profiles p
  WHERE p.role = 'establishment'
    AND NOT EXISTS (
      SELECT 1 FROM location_verifications lv
      WHERE lv.name = 'Secdea Beach Resort' AND lv.status = 'pending'
    )
  LIMIT 1;

END $$;
