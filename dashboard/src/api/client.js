import { ENV } from '../config/env';

export class ApiError extends Error {
  constructor({ status, code, message, details }) {
    super(message || `HTTP ${status}`);
    this.name = 'ApiError';
    this.status = status;
    this.code = code || 'API_ERROR';
    this.details = details;
  }
}

let _tokenGetter = () => null;
let _onUnauthorized = () => {};

export function configureApiAuth({ getToken, onUnauthorized }) {
  _tokenGetter = getToken;
  _onUnauthorized = onUnauthorized;
}

export async function apiRequest(path, { method = 'GET', body, tokenOverride } = {}) {
  const token = tokenOverride ?? _tokenGetter();
  const headers = { 'Content-Type': 'application/json' };
  if (token) {
    headers.Authorization = `Bearer ${token}`;
  }

  const res = await fetch(`${ENV.apiBaseUrl}${path}`, {
    method,
    headers,
    body: body !== undefined ? JSON.stringify(body) : undefined,
  });

  const text = await res.text();
  let data = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = { message: text };
  }

  if (!res.ok) {
    if (res.status === 401) {
      _onUnauthorized();
    }
    const errObj = data?.error || data || {};
    throw new ApiError({
      status: res.status,
      code: errObj.code || `HTTP_${res.status}`,
      message: errObj.message || data?.message || `Request failed (${res.status})`,
      details: errObj,
    });
  }

  return data;
}
