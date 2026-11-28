// Build-time settings (see .env.example). Empty API URL = same origin.
export const API_URL: string = (import.meta.env.VITE_API_URL ?? "").replace(/\/$/, "");
export const PASSWORD_MIN_LENGTH: number = Number(import.meta.env.VITE_PASSWORD_MIN_LENGTH ?? 8) || 8;
export const MAX_UPLOAD_MB: number = Number(import.meta.env.VITE_MAX_UPLOAD_MB ?? 5) || 5;
export const MAX_UPLOAD_BYTES: number = MAX_UPLOAD_MB * 1024 * 1024;
export const IMAGE_TYPES = ["image/jpeg", "image/png", "image/gif", "image/webp"] as const;
