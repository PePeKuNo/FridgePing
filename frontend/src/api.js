const API_URL = import.meta.env.VITE_API_URL ?? "http://localhost:8000";

async function request(path, options = {}) {
  const response = await fetch(`${API_URL}${path}`, {
    headers: { "Content-Type": "application/json", ...(options.headers || {}) },
    ...options,
  });

  if (!response.ok) {
    const message = await response.text();
    throw new Error(message || `Błąd HTTP ${response.status}`);
  }

  return response.json();
}

export function getHealth() {
  return request("/health");
}

export function getItems() {
  return request("/items");
}

export function getExpiringItems(days = 3) {
  return request(`/items/expiring?days=${days}`);
}

export function getStats() {
  return request("/stats");
}

export function createItem(item) {
  return request("/items", {
    method: "POST",
    body: JSON.stringify(item),
  });
}
