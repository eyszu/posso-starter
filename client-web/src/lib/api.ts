import { API_URL } from "./config";

// ---- Types: mirror the JSON the Crystal API returns -------------------------

export interface User {
  id: number;
  email: string;
  email_verified_at?: string;
  created_at: string;
}

export interface Post {
  id: number;
  user_id: number;
  title: string;
  body: string;
  image_url: string | null;
  created_at: string;
}

export interface PostPage {
  posts: Post[];
  next_before: number | null;
}

export interface LoginResult {
  token: string;
  token_type: "Bearer";
  expires_at: string;
  user: User;
}

// ---- Errors -----------------------------------------------------------------

/** status 0 means the server could not be reached at all. */
export class ApiError extends Error {
  readonly status: number;
  constructor(status: number, message: string) {
    super(message);
    this.name = "ApiError";
    this.status = status;
  }
}

export function errorMessage(err: unknown): string {
  return err instanceof Error ? err.message : "Something went wrong. Try again.";
}

// ---- Token storage ----------------------------------------------------------
// localStorage keeps the user signed in across reloads, but any script on the
// page can read it. Keep third-party scripts out of this app, or switch the API
// to httpOnly cookies if that trade-off matters for you.

const TOKEN_KEY = "starter.token";

export function getToken(): string | null {
  try {
    return localStorage.getItem(TOKEN_KEY);
  } catch {
    return null;
  }
}

export function setToken(token: string): void {
  try {
    localStorage.setItem(TOKEN_KEY, token);
  } catch {
    /* storage unavailable: the session lasts until reload */
  }
}

export function clearToken(): void {
  try {
    localStorage.removeItem(TOKEN_KEY);
  } catch {
    /* ignore */
  }
}

let onUnauthorized: (() => void) | undefined;

/** Called when the API rejects a token we sent (expired or revoked). */
export function setUnauthorizedHandler(handler: () => void): void {
  onUnauthorized = handler;
}

// ---- Transport --------------------------------------------------------------

interface RequestOptions {
  method?: string;
  /** Sent as JSON. */
  json?: unknown;
  /** Sent as multipart. The browser sets the boundary, so do not set Content-Type. */
  form?: FormData;
}

async function request<T>(path: string, options: RequestOptions = {}): Promise<T> {
  const headers: Record<string, string> = { Accept: "application/json" };
  const token = getToken();
  if (token) headers["Authorization"] = `Bearer ${token}`;

  let body: BodyInit | undefined;
  if (options.form) {
    body = options.form;
  } else if (options.json !== undefined) {
    headers["Content-Type"] = "application/json";
    body = JSON.stringify(options.json);
  }

  let res: Response;
  try {
    res = await fetch(API_URL + path, { method: options.method ?? "GET", headers, body });
  } catch {
    throw new ApiError(0, "Can't reach the server. Check that the API is running.");
  }

  if (res.status === 204) return undefined as T;

  const text = await res.text();
  let data: unknown;
  try {
    data = text ? JSON.parse(text) : undefined;
  } catch {
    data = undefined;
  }

  if (!res.ok) {
    if (res.status === 401 && token) onUnauthorized?.();
    const message =
      typeof data === "object" && data !== null && "error" in data
        ? String((data as { error: unknown }).error)
        : `Request failed (${res.status}).`;
    throw new ApiError(res.status, message);
  }
  return data as T;
}

// ---- Endpoints --------------------------------------------------------------

export const api = {
  register: (email: string, password: string) =>
    request<{ message: string; user: { id: number; email: string } }>("/api/register", {
      method: "POST",
      json: { email, password },
    }),

  resendVerification: (email: string) =>
    request<{ message: string }>("/api/resend-verification", { method: "POST", json: { email } }),

  login: (email: string, password: string) =>
    request<LoginResult>("/api/login", { method: "POST", json: { email, password } }),

  logout: () => request<void>("/api/logout", { method: "POST" }),

  me: () => request<User>("/api/me"),

  listPosts: (before?: number | null, limit = 12) => {
    const query = new URLSearchParams({ limit: String(limit) });
    if (before) query.set("before", String(before));
    return request<PostPage>(`/api/posts?${query}`);
  },

  getPost: (id: string | number) => request<Post>(`/api/posts/${encodeURIComponent(String(id))}`),

  createPost: (form: FormData) => request<Post>("/api/posts", { method: "POST", form }),
};

/** Turns an API path like /uploads/abc.png into a URL the browser can load. */
export function assetUrl(path: string | null): string | undefined {
  if (!path) return undefined;
  if (/^(blob:|data:|https?:)/.test(path)) return path;
  return API_URL + path;
}
