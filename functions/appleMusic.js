/**
 * Apple Music on the website (MusicKit on the Web) needs a developer token: a JSON Web Token signed with the
 * MusicKit private key from the Apple Developer account. The website asks for one when someone connects Apple
 * Music during practice. Each token only works on the origins listed here and expires after a few hours.
 */
const crypto = require("crypto");

const TOKEN_HOURS = 12;
const ORIGINS = ["https://yogatechie.com", "https://www.yogatechie.com", "http://localhost:5173"];

/** Reused until an hour before it expires, so most calls don't sign anything */
let cached = null;

const base64url = (value) => Buffer.from(value).toString("base64url");

function developerToken(privateKey, keyId, teamId) {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.keyId === keyId && cached.expires - now > 3600) return cached;
  const header = { alg: "ES256", kid: keyId };
  const payload = { iss: teamId, iat: now, exp: now + TOKEN_HOURS * 3600, origin: ORIGINS };
  const unsigned = `${base64url(JSON.stringify(header))}.${base64url(JSON.stringify(payload))}`;
  // ES256 signatures in a JWT are the raw r||s pair, not DER
  const signature = crypto.sign("sha256", Buffer.from(unsigned), { key: privateKey, dsaEncoding: "ieee-p1363" });
  cached = { token: `${unsigned}.${signature.toString("base64url")}`, expires: payload.exp, keyId };
  return cached;
}

module.exports = { developerToken };
