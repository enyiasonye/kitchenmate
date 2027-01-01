// The sign-in half of the HEB adapter: the only code importing the auth SDK (ADR 5).
import { exchangeCode, refreshTokens, upsertUser } from "heb-auth-unofficial";

export { buildAuthUrl, createOAuthContext } from "heb-auth-unofficial";

const toTokens = (r: Awaited<ReturnType<typeof refreshTokens>>) => ({
  accessToken: r.access_token,
  refreshToken: r.refresh_token,
  idToken: r.id_token,
  expiresIn: r.expires_in,
});

export const heb = {
  refresh: async (refreshToken: string) =>
    toTokens(await refreshTokens({ refreshToken })),
  exchange: async (code: string, codeVerifier: string) =>
    toTokens(await exchangeCode({ code, codeVerifier })),
  /** The app registers the user after signing in. */
  register: async (tokens: { accessToken: string; idToken?: string }) => {
    const { accessToken, idToken } = tokens;
    if (idToken) await upsertUser({ accessToken, idToken });
  },
};
