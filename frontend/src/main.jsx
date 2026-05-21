import React, { useEffect, useMemo, useState } from "react";
import { createRoot } from "react-dom/client";
import { AlertTriangle, CalendarClock, CheckCircle2, Plus, RefreshCw, Refrigerator, Server } from "lucide-react";
import { createItem, getExpiringItems, getHealth, getItems, getStats } from "./api";
import "./styles.css";

function formatDate(value) {
  return new Intl.DateTimeFormat("pl-PL", { dateStyle: "medium" }).format(new Date(value));
}

function daysUntil(value) {
  const today = new Date();
  today.setHours(0, 0, 0, 0);
  const target = new Date(value);
  target.setHours(0, 0, 0, 0);
  return Math.round((target - today) / 86400000);
}

function StatusPill({ ok, label }) {
  return (
    <span className={`pill ${ok ? "pillOk" : "pillWarn"}`}>
      {ok ? <CheckCircle2 size={15} /> : <AlertTriangle size={15} />}
      {label}
    </span>
  );
}

function App() {
  const [items, setItems] = useState([]);
  const [expiring, setExpiring] = useState([]);
  const [health, setHealth] = useState(null);
  const [stats, setStats] = useState(null);
  const [mode, setMode] = useState("all");
  const [form, setForm] = useState({ name: "", quantity: 1, expires_at: "" });
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  const visibleItems = mode === "expiring" ? expiring : items;

  const summary = useMemo(() => {
    const expired = items.filter((item) => daysUntil(item.expires_at) < 0).length;
    return {
      all: items.length,
      expiring: expiring.length,
      expired,
    };
  }, [items, expiring]);

  async function loadData() {
    setError("");
    setLoading(true);
    try {
      const [healthData, itemsData, expiringData, statsData] = await Promise.all([
        getHealth(),
        getItems(),
        getExpiringItems(3),
        getStats(),
      ]);
      setHealth(healthData);
      setItems(itemsData);
      setExpiring(expiringData);
      setStats(statsData);
    } catch (err) {
      setError("Nie udało się połączyć z API. Sprawdź backend, PostgreSQL i Redis.");
    } finally {
      setLoading(false);
    }
  }

  async function submitItem(event) {
    event.preventDefault();
    setError("");
    try {
      await createItem({
        name: form.name,
        quantity: Number(form.quantity),
        expires_at: form.expires_at,
      });
      setForm({ name: "", quantity: 1, expires_at: "" });
      await loadData();
    } catch (err) {
      setError("Nie udało się dodać produktu. Sprawdź dane formularza.");
    }
  }

  useEffect(() => {
    loadData();
  }, []);

  return (
    <main className="appShell">
      <header className="topbar">
        <div className="brand">
          <Refrigerator size={28} />
          <div>
            <h1>FridgePing</h1>
            <p>Panel produktów w lodówce</p>
          </div>
        </div>
        <button className="iconButton" onClick={loadData} aria-label="Odśwież dane" title="Odśwież dane">
          <RefreshCw size={18} />
        </button>
      </header>

      <section className="statusBand">
        <div className="metric">
          <span>Produkty</span>
          <strong>{summary.all}</strong>
        </div>
        <div className="metric">
          <span>Wygasają do 3 dni</span>
          <strong>{summary.expiring}</strong>
        </div>
        <div className="metric">
          <span>Po terminie</span>
          <strong>{summary.expired}</strong>
        </div>
        <div className="serviceState">
          <Server size={18} />
          {health ? (
            <>
              <StatusPill ok={health.postgres} label="PostgreSQL" />
              <StatusPill ok={health.redis} label="Redis" />
            </>
          ) : (
            <span className="muted">Brak statusu</span>
          )}
        </div>
      </section>

      {error && <div className="notice">{error}</div>}

      <section className="workspace">
        <form className="entryPanel" onSubmit={submitItem}>
          <h2>Dodaj produkt</h2>
          <label>
            Nazwa
            <input
              value={form.name}
              maxLength={120}
              onChange={(event) => setForm({ ...form, name: event.target.value })}
              placeholder="Mleko"
              required
            />
          </label>
          <label>
            Ilość
            <input
              type="number"
              min="1"
              max="999"
              value={form.quantity}
              onChange={(event) => setForm({ ...form, quantity: event.target.value })}
              required
            />
          </label>
          <label>
            Data ważności
            <input
              type="date"
              value={form.expires_at}
              onChange={(event) => setForm({ ...form, expires_at: event.target.value })}
              required
            />
          </label>
          <button className="primaryButton" type="submit">
            <Plus size={18} />
            Dodaj
          </button>
        </form>

        <section className="listPanel">
          <div className="listHeader">
            <div>
              <h2>Produkty</h2>
              <p>{stats ? `${stats.total_requests} zapytań API` : "Statystyki Redis"}</p>
            </div>
            <div className="segments" role="tablist" aria-label="Widok produktów">
              <button className={mode === "all" ? "active" : ""} onClick={() => setMode("all")} type="button">
                Wszystkie
              </button>
              <button className={mode === "expiring" ? "active" : ""} onClick={() => setMode("expiring")} type="button">
                Wygasające
              </button>
            </div>
          </div>

          {loading ? (
            <div className="emptyState">Ładowanie danych...</div>
          ) : visibleItems.length === 0 ? (
            <div className="emptyState">Brak produktów w tym widoku.</div>
          ) : (
            <div className="itemList">
              {visibleItems.map((item) => {
                const remaining = daysUntil(item.expires_at);
                const tone = remaining < 0 ? "expired" : remaining <= 3 ? "soon" : "fresh";
                return (
                  <article className="itemRow" key={item.id}>
                    <div className="itemName">
                      <strong>{item.name}</strong>
                      <span>Ilość: {item.quantity}</span>
                    </div>
                    <div className={`dateBadge ${tone}`}>
                      <CalendarClock size={16} />
                      <span>{formatDate(item.expires_at)}</span>
                    </div>
                  </article>
                );
              })}
            </div>
          )}
        </section>
      </section>
    </main>
  );
}

createRoot(document.getElementById("root")).render(<App />);
