// Local candidate only. Deploy only in a separately authorized function release.
// Requires deployment secrets SUPABASE_URL, SUPABASE_ANON_KEY,
// SUPABASE_SERVICE_ROLE_KEY, USERNAME_RATE_LIMIT_PEPPER. Never log credentials.

const json = (status: number, body: Record<string, unknown>, origin?: string) =>
  new Response(JSON.stringify(body), {
    status,
    headers: {
      ...(origin ? {
        'Access-Control-Allow-Origin': origin,
        'Vary': 'Origin',
        'Access-Control-Allow-Headers': 'authorization, apikey, content-type',
        'Access-Control-Allow-Methods': 'POST, OPTIONS',
      } : {}),
      'Content-Type': 'application/json',
    },
  });

async function digest(value: string, pepper: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    'raw', new TextEncoder().encode(pepper), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'],
  );
  const signed = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(value));
  return [...new Uint8Array(signed)].map((byte) => byte.toString(16).padStart(2, '0')).join('');
}

Deno.serve(async (request: Request) => {
  const origin = request.headers.get('origin') ?? undefined;
  const allowedOrigins = (Deno.env.get('ALLOWED_APP_ORIGINS') ?? '')
    .split(',').map((value) => value.trim()).filter((value) => value.length > 0);
  if (origin && !allowedOrigins.includes(origin)) return json(403, { error: 'Sign-in failed.' });
  if (request.method === 'OPTIONS') {
    return new Response(null, { status: 204, headers: origin ? {
      'Access-Control-Allow-Origin': origin,
      'Vary': 'Origin',
      'Access-Control-Allow-Headers': 'authorization, apikey, content-type',
      'Access-Control-Allow-Methods': 'POST, OPTIONS',
    } : {} });
  }
  if (request.method !== 'POST') return json(405, { error: 'Sign-in failed.' }, origin);

  const url = Deno.env.get('SUPABASE_URL');
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const pepper = Deno.env.get('USERNAME_RATE_LIMIT_PEPPER');
  if (!url || !anonKey || !serviceKey || !pepper || allowedOrigins.length === 0) {
    return json(503, { error: 'Sign-in is temporarily unavailable.' }, origin);
  }

  let username = '';
  let password = '';
  try {
    const payload = await request.json();
    username = typeof payload?.username === 'string' ? payload.username.trim() : '';
    password = typeof payload?.password === 'string' ? payload.password : '';
  } catch (_) {
    return json(400, { error: 'Sign-in failed.' }, origin);
  }
  if (!/^[A-Za-z0-9_.]{4,30}$/.test(username) || password.length === 0 || password.length > 1024) {
    return json(401, { error: 'Sign-in failed.' }, origin);
  }

  // Supabase Edge supplies CF-Connecting-IP. Fail closed if no trusted network
  // identity is supplied; never trust a client-provided forwarding header.
  const clientNetwork = request.headers.get('cf-connecting-ip');
  if (!clientNetwork) return json(503, { error: 'Sign-in is temporarily unavailable.' }, origin);
  const [networkDigest, usernameDigest] = await Promise.all([
    digest(`network:${clientNetwork}`, pepper),
    digest(`username:${username.toLowerCase()}`, pepper),
  ]);

  try {
    const rate = await fetch(`${url}/rest/v1/rpc/consume_username_signin_rate_limit`, {
      method: 'POST',
      headers: { apikey: serviceKey, Authorization: `Bearer ${serviceKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ p_network_digest: networkDigest, p_username_digest: usernameDigest }),
    });
    if (!rate.ok || await rate.json() !== true) return json(429, { error: 'Sign-in failed.' }, origin);

    const lookup = await fetch(`${url}/rest/v1/rpc/resolve_username_signin_email`, {
      method: 'POST',
      headers: { apikey: serviceKey, Authorization: `Bearer ${serviceKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ p_username: username }),
    });
    if (!lookup.ok) return json(401, { error: 'Sign-in failed.' }, origin);
    const resolvedEmail = await lookup.json();
    const email = typeof resolvedEmail === 'string' ? resolvedEmail : '';
    const authResponse = await fetch(`${url}/auth/v1/token?grant_type=password`, {
      method: 'POST',
      headers: { apikey: anonKey, 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: email || 'invalid-user@invalid.samnav', password }),
    });
    if (!email || !authResponse.ok) return json(401, { error: 'Sign-in failed.' }, origin);
    const session = await authResponse.json();
    if (typeof session?.access_token !== 'string' || typeof session?.refresh_token !== 'string') {
      return json(401, { error: 'Sign-in failed.' }, origin);
    }
    return json(200, { access_token: session.access_token, refresh_token: session.refresh_token }, origin);
  } catch (_) {
    return json(401, { error: 'Sign-in failed.' }, origin);
  } finally {
    // Do not log or retain username/password, resolved email, IP, or tokens.
    username = '';
    password = '';
  }
});
