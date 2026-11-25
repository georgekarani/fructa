// Config registry, the human face of the app's machine contract.
//
// The snapshot keys (`benchmark.cbr`, `insurance.launched`, …) are the strings
// the Flutter side reads (see remote_config.dart) and snapshot.ts publishes.
// We do NOT rename them, that would break the app in lockstep. Instead this
// registry decides how each key is LABELLED and EDITED, so an operator sees
// "Central Bank Rate" with a number field, not `benchmark.cbr` with raw JSON.
//
// Keys with no entry degrade gracefully: we infer an editor from the value's
// shape (bool → toggle, string → text, string[] → chips, else → JSON), so
// adding a key never requires touching this file, it just gets a nicer editor
// when you describe it here.

export type FieldKind = "rate" | "flag" | "text" | "stringList" | "table" | "json" | "number" | "holidays";

export interface TableColumn {
  key: string; // property name on each row object
  label: string;
  type: "text" | "number";
  suffix?: string; // e.g. "%"
}

interface Base {
  label: string;
  help: string;
  group: string;
  /** Prefill used when creating this key from the "Add predefined key" list. */
  seed?: unknown;
}

export type Field =
  | (Base & { kind: "rate"; showMeta?: boolean }) // { rate, as_of?, source? }
  | (Base & { kind: "flag" }) // boolean
  | (Base & { kind: "text"; multiline?: boolean }) // JSON string
  | (Base & { kind: "stringList" }) // JSON string[]
  | (Base & {
      kind: "table";
      rowsKey: string; // property holding the row array
      columns: TableColumn[];
      addLabel: string;
      totalKey?: string; // if set, sum a column into this property
      totalFromColumn?: string;
    })
  | (Base & { kind: "json" }) // free-form, current behaviour
  | (Base & { kind: "number"; unit?: string; min?: number; max?: number; step?: number }) // plain JSON number
  | (Base & { kind: "holidays" }); // JSON array of { date, name, kind, confirmed }

// ── The registry ──────────────────────────────────────────────────────────

export const CONFIG_SCHEMA: Record<string, Field> = {
  // Benchmarks, the market anchors, highest-churn operator keys.
  "benchmark.inflation": {
    kind: "rate",
    group: "Benchmarks",
    label: "Inflation (headline CPI)",
    help: "KNBS month-on-month headline inflation. Drives the real-yield line on the hero and the market context card.",
  },
  "benchmark.cbr": {
    kind: "rate",
    group: "Benchmarks",
    label: "Central Bank Rate (CBR)",
    help: "CBK policy rate. Reset at MPC meetings, roughly every two months.",
  },
  "benchmark.tbill_91": {
    kind: "rate",
    group: "Benchmarks",
    label: "91-day T-bill",
    help: "Latest CBK auction weighted-average rate. The risk-free anchor every fund is measured against.",
  },
  "benchmark.tbill_182": {
    kind: "rate",
    group: "Benchmarks",
    label: "182-day T-bill",
    help: "Latest CBK auction weighted-average rate. Middle of the yield curve.",
  },
  "benchmark.tbill_364": {
    kind: "rate",
    group: "Benchmarks",
    label: "364-day T-bill",
    help: "Latest CBK auction weighted-average rate. Long end of the yield curve.",
  },
  "benchmark.wht_pct": {
    kind: "rate",
    group: "Benchmarks",
    label: "Withholding tax",
    help: "WHT rate used to compute net-of-tax yield. 15% for residents on most funds.",
    showMeta: false, // no as-of / source, it's a policy constant, not a dated print
  },

  // Insurance. Combined ratio by class, from the IRA quarterly industry
  // release. There is NO published per-insurer combined ratio in Kenya, only
  // these class-wide figures, so this is the honest ceiling of what we can say
  // about underwriting profitability. Above 100 means the class pays out more
  // than it takes in. Leave a key unset and its bar simply does not render.
  "insure.cr.motor_private": {
    kind: "rate",
    group: "Insurance",
    label: "Combined ratio, motor private",
    help: "IRA industry release. Above 100 = the class loses money. Latest published: 109.9.",
  },
  "insure.cr.motor_commercial": {
    kind: "rate",
    group: "Insurance",
    label: "Combined ratio, motor commercial",
    help: "IRA industry release. Latest published: 113.3.",
  },
  "insure.cr.medical": {
    kind: "rate",
    group: "Insurance",
    label: "Combined ratio, medical",
    help: "IRA industry release. Latest published: 103.6.",
  },
  "insure.cr.marine": {
    kind: "rate",
    group: "Insurance",
    label: "Combined ratio, marine",
    help: "IRA industry release. Latest published: 77.4. The healthiest general class.",
  },

  // Feature flags.
  "insurance.launched": {
    kind: "flag",
    group: "Feature flags",
    label: "Insurance live",
    help: "Shows the insurance spotlight on Markets and enables the Insure tab.",
  },

  "statements.enabled": {
    kind: "flag",
    group: "Feature flags",
    label: "Statement check live",
    help: "Shows Check a statement in Portfolio and Pro, and lets the statement-day reminder send. Leave off until the reader ships in a store build.",
  },

  // Pro tuning: thresholds the app uses for smart alerts, Should I switch?
  // and the Today "Your money" cards. Each is a plain number; unset keys fall
  // back to the value in the app, so nothing changes until you publish one.
  "pro.underpaid_pts": {
    kind: "number",
    group: "Pro tuning",
    label: "Underpaid alert threshold",
    help: "A statement that credits this many points a year or more below the published rate raises the \"pays less than it publishes\" alert and marks the fund to watch.",
    unit: "pts",
    min: 0.05,
    max: 2,
    step: 0.05,
    seed: 0.3,
  },
  "pro.switch_floor_kes": {
    kind: "number",
    group: "Pro tuning",
    label: "Worth switching, KES",
    help: "A move must gain at least this much a year, after tax and transit days, to be called worth it and to raise the better-fund alert.",
    unit: "KES a year",
    min: 0,
    max: 100000,
    step: 100,
    seed: 500,
  },
  "pro.switch_floor_usd": {
    kind: "number",
    group: "Pro tuning",
    label: "Worth switching, USD",
    help: "The same floor for USD holdings.",
    unit: "USD a year",
    min: 0,
    max: 1000,
    step: 1,
    seed: 5,
  },
  "pro.transit_days": {
    kind: "number",
    group: "Pro tuning",
    label: "Days in transit",
    help: "Days the money earns nothing between withdrawing from one fund and landing in another. The switch maths subtracts this; users can still change it on the screen.",
    unit: "days",
    min: 0,
    max: 14,
    step: 1,
    seed: 3,
  },
  "pro.rank_top": {
    kind: "number",
    group: "Pro tuning",
    label: "Top places for rank alerts",
    help: "A followed fund dropping out of this many top places among similar funds raises the rank alert.",
    unit: "places",
    min: 1,
    max: 20,
    step: 1,
    seed: 5,
  },
  "pro.today_switch_pts": {
    kind: "number",
    group: "Pro tuning",
    label: "Today switch card threshold",
    help: "Today shows \"X pays N pts more than your fund\" only when the best fund beats the user's by at least this many net points.",
    unit: "pts",
    min: 0,
    max: 3,
    step: 0.05,
    seed: 0.25,
  },

  // Statements, what the app needs to read each manager's PDF. Read on the
  // device only: no statement, password or balance ever reaches the server.
  "statements.managers": {
    kind: "table",
    group: "Statements",
    label: "Fund managers we read",
    help: "One row per manager. Match is a case-insensitive pattern found in the statement text. Password hint is shown on the locked-PDF screen. Release day is the day of the month statements usually arrive; the reminder push goes out that morning to users who hold or have checked that manager.",
    rowsKey: "managers",
    addLabel: "Add manager",
    columns: [
      { key: "key", label: "Key", type: "text" },
      { key: "name", label: "Name", type: "text" },
      { key: "match", label: "Match", type: "text" },
      { key: "password_hint", label: "Password hint", type: "text" },
      { key: "release_day", label: "Release day", type: "number" },
    ],
    seed: {
      managers: [
        {
          key: "lofty_corban",
          name: "Lofty-Corban",
          match: "lofty[\\s-]*corban",
          password_hint: "Usually your member number",
          release_day: 5,
        },
      ],
    },
  },

  // Search.
  "search.placeholder": {
    kind: "text",
    group: "Search",
    label: "Search placeholder",
    help: "Hint text inside the global search field when it's empty.",
  },
  "search.suggestions": {
    kind: "stringList",
    group: "Search",
    label: "Search suggestion chips",
    help: "Chips offered under the empty search field. Tapped, they run as a query.",
  },

  // Market (CMA), authoritative quarterly figures. Editable grid, not a blob.
  "market.aum_by_fund_type": {
    kind: "table",
    group: "Market (CMA)",
    label: "Market by fund type",
    help: "Authoritative AUM split from the CMA CIS quarterly report. Powers the Markets donut, the real market, not the funds we happen to track.",
    rowsKey: "types",
    addLabel: "Add fund type",
    totalKey: "total_kes",
    totalFromColumn: "aum_kes",
    columns: [
      { key: "type", label: "Type", type: "text" },
      { key: "aum_kes", label: "AUM (KES)", type: "number" },
      { key: "share", label: "Share", type: "number", suffix: "%" },
    ],
    seed: {
      as_of: "2026-03-31",
      source: "CMA CIS Quarterly Report Q1 2026",
      types: [
        { type: "mmf", aum_kes: 442199966997, share: 51.9 },
        { type: "special", aum_kes: 203565448012, share: 23.9 },
        { type: "fixed_income", aum_kes: 198991286618, share: 23.4 },
        { type: "equity", aum_kes: 4751495471, share: 0.6 },
        { type: "balanced", aum_kes: 2200313187, share: 0.3 },
      ],
    },
  },
  "market.asset_classes": {
    kind: "table",
    group: "Market (CMA)",
    label: "Market by asset class",
    help: "CMA CIS Table 9, where the whole market's money actually sits. Feeds the market context card.",
    rowsKey: "classes",
    addLabel: "Add asset class",
    columns: [
      { key: "class", label: "Class", type: "text" },
      { key: "share", label: "Share", type: "number", suffix: "%" },
    ],
    seed: {
      as_of: "2026-03-31",
      source: "CMA CIS Quarterly Report Q1 2026",
      classes: [
        { class: "gok", share: 44.0 },
        { class: "fixed_deposits", share: 23.5 },
        { class: "cash", share: 14.1 },
        { class: "unlisted", share: 8.8 },
        { class: "listed", share: 7.0 },
        { class: "offshore", share: 1.9 },
        { class: "other_cis", share: 0.4 },
        { class: "alternative", share: 0.3 },
      ],
    },
  },

  // Market calendar. Weekends and NSE hours (9:00 to 15:00) are built into the
  // app; this lists only the extra closed days. Idd dates follow the moon
  // sighting, so they sit as expected until the gazette lands, and only a
  // confirmed row closes the market in the app.
  "market.holidays": {
    kind: "holidays",
    group: "Market calendar",
    label: "Public holidays",
    help: "Days the NSE is closed on top of weekends. Today shows Closed, the ticker holds the last close and the stocks strip names the next open. Only confirmed rows count.",
    seed: [
      { date: "2026-10-20", name: "Mashujaa Day", kind: "fixed", confirmed: true },
      { date: "2026-12-12", name: "Jamhuri Day", kind: "fixed", confirmed: true },
      { date: "2026-12-25", name: "Christmas Day", kind: "fixed", confirmed: true },
      { date: "2026-12-26", name: "Boxing Day", kind: "fixed", confirmed: true },
      { date: "2027-01-01", name: "New Year's Day", kind: "fixed", confirmed: true },
    ],
  },
};

// Groups render in this order; anything else falls after, alphabetically.
export const GROUP_ORDER = [
  "Benchmarks",
  "Feature flags",
  "Market (CMA)",
  "Market calendar",
  "Statements",
  "Pro tuning",
  "Search",
  "Onboarding",
  "Learn",
];

export function groupRank(g: string): number {
  const i = GROUP_ORDER.indexOf(g);
  return i === -1 ? GROUP_ORDER.length : i;
}

// ── Key helpers ─────────────────────────────────────────────────────────────

export const ns = (key: string) => (key.includes(".") ? key.split(".")[0] : "misc");

function titleCase(s: string): string {
  return s
    .replace(/[_-]+/g, " ")
    .replace(/\s+/g, " ")
    .trim()
    .replace(/\b\w/g, (c) => c.toUpperCase());
}

/** Human group for an unschema'd key: its namespace, title-cased. */
function inferredGroup(key: string): string {
  return titleCase(ns(key));
}

/** Human label for an unschema'd key: the part after the first dot. */
function inferredLabel(key: string): string {
  const tail = key.includes(".") ? key.slice(key.indexOf(".") + 1) : key;
  return titleCase(tail) || titleCase(key);
}

/** Resolve the editor+copy for a row: registry first, else inferred by shape. */
export function fieldFor(row: { key: string; value: unknown }): Field {
  const s = CONFIG_SCHEMA[row.key];
  if (s) return s;

  const group = inferredGroup(row.key);
  const label = inferredLabel(row.key);
  const v = row.value;

  if (typeof v === "boolean") return { kind: "flag", label, help: "", group };
  if (typeof v === "number") return { kind: "number", label, help: "", group };
  if (typeof v === "string")
    return { kind: "text", label, help: "", group, multiline: v.length > 60 };
  if (Array.isArray(v) && v.every((x) => typeof x === "string"))
    return { kind: "stringList", label, help: "", group };
  return { kind: "json", label, help: "", group };
}

// ── Value models (input-friendly, all strings) ──────────────────────────────

export type RateModel = { rate: string; as_of: string; source: string };
export type TableModel = { as_of: string; source: string; rows: Record<string, string>[] };
export type HolidayKind = "fixed" | "moon" | "declared";
export type HolidayRow = { date: string; name: string; kind: HolidayKind; confirmed: boolean };
export type HolidayModel = { holidays: HolidayRow[] };
export type Model = RateModel | TableModel | HolidayModel | boolean | string | string[];

const HOLIDAY_KINDS: HolidayKind[] = ["fixed", "moon", "declared"];
const ISO_DAY = /^\d{4}-\d{2}-\d{2}$/;

/** Rows in date order, so the stored array and the editor agree. */
export function sortHolidays(rows: HolidayRow[]): HolidayRow[] {
  return [...rows].sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : 0));
}

/** Noon UTC keeps a YYYY-MM-DD on its own calendar day in any time zone. */
export function holidayDay(iso: string): Date {
  return new Date(iso + "T12:00:00Z");
}

function asRecord(v: unknown): Record<string, unknown> {
  return v && typeof v === "object" && !Array.isArray(v) ? (v as Record<string, unknown>) : {};
}

/** Build an editable model from the stored value. */
export function parseModel(field: Field, value: unknown): Model {
  switch (field.kind) {
    case "rate": {
      const o = asRecord(value);
      return {
        rate: o.rate != null ? String(o.rate) : "",
        as_of: typeof o.as_of === "string" ? o.as_of : "",
        source: typeof o.source === "string" ? o.source : "",
      };
    }
    case "flag":
      return value === true;
    case "text":
      return typeof value === "string" ? value : value == null ? "" : JSON.stringify(value);
    case "stringList":
      return Array.isArray(value) ? value.filter((x): x is string => typeof x === "string") : [];
    case "table": {
      const o = asRecord(value);
      const rows = Array.isArray(o[field.rowsKey]) ? (o[field.rowsKey] as unknown[]) : [];
      return {
        as_of: typeof o.as_of === "string" ? o.as_of : "",
        source: typeof o.source === "string" ? o.source : "",
        rows: rows.map((r) => {
          const rr = asRecord(r);
          const cells: Record<string, string> = {};
          for (const col of field.columns) cells[col.key] = rr[col.key] != null ? String(rr[col.key]) : "";
          return cells;
        }),
      };
    }
    case "json":
      return typeof value === "string" ? value : JSON.stringify(value, null, 2);
    case "number":
      return typeof value === "number" ? String(value) : "";
    case "holidays": {
      const arr = Array.isArray(value) ? value : [];
      const rows: HolidayRow[] = [];
      for (const r of arr) {
        const o = asRecord(r);
        if (typeof o.date !== "string" || typeof o.name !== "string") continue;
        const kind = HOLIDAY_KINDS.includes(o.kind as HolidayKind) ? (o.kind as HolidayKind) : "fixed";
        // Same rule as the app: a missing flag reads as confirmed, except for a
        // moon-sighting date, which must be confirmed explicitly.
        const confirmed = typeof o.confirmed === "boolean" ? o.confirmed : kind !== "moon";
        rows.push({ date: o.date, name: o.name, kind, confirmed });
      }
      return { holidays: sortHolidays(rows) };
    }
  }
}

export function defaultModel(field: Field): Model {
  if (field.seed !== undefined) return parseModel(field, field.seed);
  switch (field.kind) {
    case "rate":
      return { rate: "", as_of: "", source: "" };
    case "flag":
      return false;
    case "text":
      return "";
    case "stringList":
      return [];
    case "table":
      return { as_of: "", source: "", rows: [] };
    case "json":
      return "";
    case "number":
      return "";
    case "holidays":
      return { holidays: [] };
  }
}

/** Serialize a model into the string the `value` form field carries. */
export function serializeValue(field: Field, model: Model): string {
  switch (field.kind) {
    case "rate": {
      const m = model as RateModel;
      const out: Record<string, unknown> = { rate: Number(m.rate) };
      if (field.showMeta !== false) {
        if (m.as_of.trim()) out.as_of = m.as_of.trim();
        if (m.source.trim()) out.source = m.source.trim();
      }
      return JSON.stringify(out);
    }
    case "flag":
      return JSON.stringify(model as boolean);
    case "text":
      return JSON.stringify(model as string);
    case "stringList":
      return JSON.stringify((model as string[]).map((s) => s.trim()).filter(Boolean));
    case "table": {
      const m = model as TableModel;
      const out: Record<string, unknown> = {};
      if (m.as_of.trim()) out.as_of = m.as_of.trim();
      if (m.source.trim()) out.source = m.source.trim();
      out[field.rowsKey] = m.rows.map((r) => {
        const o: Record<string, unknown> = {};
        for (const col of field.columns) {
          o[col.key] = col.type === "number" ? Number(r[col.key]) : (r[col.key] ?? "").trim();
        }
        return o;
      });
      if (field.totalKey && field.totalFromColumn) {
        out[field.totalKey] = m.rows.reduce((s, r) => s + Number(r[field.totalFromColumn!] || 0), 0);
      }
      return JSON.stringify(out);
    }
    case "json":
      return model as string; // raw, actions.ts parses JSON-or-text
    case "number":
      return JSON.stringify(Number(model as string));
    case "holidays":
      return JSON.stringify(
        sortHolidays((model as HolidayModel).holidays).map((r) => ({
          date: r.date,
          name: r.name.trim(),
          kind: r.kind,
          confirmed: r.confirmed,
        })),
      );
  }
}

export interface Validity {
  ok: boolean;
  msg?: string;
  warn?: string;
}

export function validate(field: Field, model: Model): Validity {
  switch (field.kind) {
    case "rate": {
      const m = model as RateModel;
      if (m.rate.trim() === "") return { ok: false, msg: "Enter a rate." };
      const n = Number(m.rate);
      if (!Number.isFinite(n)) return { ok: false, msg: "Rate must be a number." };
      if (n < 0 || n > 100) return { ok: false, msg: "Rate should be between 0 and 100." };
      return { ok: true };
    }
    case "text":
      return (model as string).trim() ? { ok: true } : { ok: false, msg: "Copy can't be empty." };
    case "flag":
    case "stringList":
      return { ok: true };
    case "table": {
      const m = model as TableModel;
      if (m.rows.length === 0) return { ok: false, msg: "Add at least one row." };
      for (const [i, r] of m.rows.entries()) {
        for (const col of field.columns) {
          const cell = (r[col.key] ?? "").trim();
          if (col.type === "text" && !cell) return { ok: false, msg: `Row ${i + 1}: ${col.label} is empty.` };
          if (col.type === "number" && !Number.isFinite(Number(cell)))
            return { ok: false, msg: `Row ${i + 1}: ${col.label} must be a number.` };
        }
      }
      const shareCol = field.columns.find((c) => c.suffix === "%");
      if (shareCol) {
        const sum = m.rows.reduce((s, r) => s + Number(r[shareCol.key] || 0), 0);
        if (Math.abs(sum - 100) > 0.5) return { ok: true, warn: `Shares sum to ${sum.toFixed(1)}%, not 100%.` };
      }
      return { ok: true };
    }
    case "number": {
      const raw = (model as string).trim();
      if (!raw) return { ok: false, msg: "Enter a number." };
      const n = Number(raw);
      if (!Number.isFinite(n)) return { ok: false, msg: "That isn't a number." };
      if (field.min != null && n < field.min) return { ok: false, msg: `Use ${field.min} or more.` };
      if (field.max != null && n > field.max) return { ok: false, msg: `Use ${field.max} or less.` };
      return { ok: true };
    }
    case "holidays": {
      const rows = (model as HolidayModel).holidays;
      const seen = new Set<string>();
      for (const r of rows) {
        if (!ISO_DAY.test(r.date) || Number.isNaN(holidayDay(r.date).getTime()))
          return { ok: false, msg: `${r.date || "A row"} is not a date.` };
        if (!r.name.trim()) return { ok: false, msg: `${r.date}: add a name.` };
        if (seen.has(r.date)) return { ok: false, msg: `${r.date} is listed twice.` };
        seen.add(r.date);
      }
      // Kenya moves a Sunday holiday to the Monday. Flag it, never assume it.
      for (const r of rows) {
        if (!r.confirmed || holidayDay(r.date).getUTCDay() !== 0) continue;
        const mon = new Date(holidayDay(r.date).getTime() + 86400000).toISOString().slice(0, 10);
        if (!seen.has(mon)) return { ok: true, warn: `${r.name} falls on a Sunday. Add ${mon} if the Monday is gazetted.` };
      }
      return { ok: true };
    }
    case "json": {
      const raw = (model as string).trim();
      if (!raw) return { ok: false, msg: "Value is empty." };
      if (raw[0] === "{" || raw[0] === "[") {
        try {
          JSON.parse(raw);
        } catch {
          return { ok: false, msg: "That looks like JSON but doesn't parse." };
        }
      }
      return { ok: true };
    }
  }
}

/** The serialized form of the stored value, for dirty comparison. */
export function initialSerialized(field: Field, value: unknown): string {
  return serializeValue(field, parseModel(field, value));
}
