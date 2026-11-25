"use client";

import { useState } from "react";
import { IconPlus, IconX } from "../_icons";
import {
  type HolidayKind,
  type HolidayModel,
  type HolidayRow,
  type Model,
  holidayDay,
  sortHolidays,
} from "./schema";

/* market.holidays: the NSE's closed days on top of weekends.
 *
 * Three kinds, because they arrive differently. Fixed dates are in law and
 * close the market as soon as they are listed. Idd dates follow the moon
 * sighting, so they go in early as EXPECTED and only close the market once
 * marked gazetted. Declared days are one-offs the government announces, and
 * close it immediately. The app reads only confirmed rows. */

const DOW = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const MON = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const KIND_LABEL: Record<HolidayKind, string> = {
  fixed: "Fixed",
  moon: "Moon sighting",
  declared: "Declared",
};
const DAY_MS = 86400000;

/** Today in Nairobi as YYYY-MM-DD. Kenya keeps UTC+3 all year. */
function nairobiToday(): string {
  return new Date(Date.now() + 3 * 3600000).toISOString().slice(0, 10);
}

/** "Tue 20 Oct 2026". */
function longDay(iso: string): string {
  const d = holidayDay(iso);
  return `${DOW[d.getUTCDay()]} ${d.getUTCDate()} ${MON[d.getUTCMonth()]} ${d.getUTCFullYear()}`;
}

const isWeekend = (iso: string) => {
  const g = holidayDay(iso).getUTCDay();
  return g === 0 || g === 6;
};

const inputCls =
  "rounded-lg border border-line bg-panel2 px-3 py-2 text-[12.5px] text-ink outline-none placeholder:text-faint focus:border-gold";

export function HolidaysEditor({
  model,
  onChange,
}: {
  model: HolidayModel;
  onChange: (m: Model) => void;
}) {
  const [date, setDate] = useState("");
  const [name, setName] = useState("");
  const [kind, setKind] = useState<HolidayKind>("fixed");

  const today = nairobiToday();
  const rows = sortHolidays(model.holidays);
  const set = (next: HolidayRow[]) => onChange({ holidays: sortHolidays(next) });

  const nextClose = rows.find((r) => r.confirmed && r.date >= today && !isWeekend(r.date));
  const pending = rows.filter((r) => !r.confirmed && r.date >= today).length;

  function add() {
    if (!date || !name.trim()) return;
    const rest = rows.filter((r) => r.date !== date);
    set([...rest, { date, name: name.trim(), kind, confirmed: kind !== "moon" }]);
    setDate("");
    setName("");
  }

  function status(r: HolidayRow): { label: string; cls: string } {
    if (r.date < today) return { label: "Past", cls: "bg-panel2 text-faint" };
    if (!r.confirmed) return { label: "Expected", cls: "bg-warn/10 text-warn" };
    if (isWeekend(r.date)) return { label: "On a weekend", cls: "bg-panel2 text-faint" };
    if (r === nextClose) {
      const n = Math.round((holidayDay(r.date).getTime() - holidayDay(today).getTime()) / DAY_MS);
      return {
        label: n === 0 ? "Closed today" : n === 1 ? "Next, tomorrow" : `Next, in ${n} days`,
        cls: "bg-gold/15 text-gold",
      };
    }
    return { label: "Closes the market", cls: "bg-live/10 text-live" };
  }

  // Twelve weeks from the Monday of this week.
  const t0 = holidayDay(today);
  const monday = new Date(t0.getTime() - ((t0.getUTCDay() + 6) % 7) * DAY_MS);
  const confirmed = new Map(rows.filter((r) => r.confirmed).map((r) => [r.date, r.name]));
  const expected = new Map(rows.filter((r) => !r.confirmed).map((r) => [r.date, r.name]));
  const weeks = Array.from({ length: 12 }, (_, w) => {
    const start = new Date(monday.getTime() + w * 7 * DAY_MS);
    return {
      label: `${start.getUTCDate()} ${MON[start.getUTCMonth()]}`,
      days: Array.from({ length: 7 }, (_, i) => {
        const iso = new Date(start.getTime() + i * DAY_MS).toISOString().slice(0, 10);
        return { iso, n: Number(iso.slice(8)), weekend: i >= 5 };
      }),
    };
  });

  return (
    <div className="space-y-4">
      <div className="overflow-hidden rounded-xl border border-line bg-panel">
        {rows.map((r) => {
          const st = status(r);
          return (
            <div key={r.date} className="flex items-center gap-3 border-b border-line px-4 py-2.5 last:border-0">
              <span
                className={
                  "w-[118px] flex-none font-mono text-[12.5px] tnum " +
                  (isWeekend(r.date) || r.date < today ? "text-faint" : "text-ink")
                }
              >
                {longDay(r.date)}
              </span>
              <div className="min-w-0 flex-1">
                <input
                  value={r.name}
                  aria-label={`Name for ${r.date}`}
                  onChange={(e) => set(rows.map((x) => (x.date === r.date ? { ...x, name: e.target.value } : x)))}
                  className="w-full rounded-md border border-transparent bg-transparent px-1.5 py-1 text-[13px] text-ink outline-none hover:border-line focus:border-gold focus:bg-panel2"
                />
                <div className="px-1.5 text-[11px] text-faint">{KIND_LABEL[r.kind]}</div>
              </div>
              <span className={"flex-none rounded-full px-2 py-0.5 text-[11px] font-semibold " + st.cls}>{st.label}</span>
              {!r.confirmed && (
                <button
                  type="button"
                  onClick={() => set(rows.map((x) => (x.date === r.date ? { ...x, confirmed: true } : x)))}
                  aria-label={`Mark ${r.name} as gazetted`}
                  className="flex-none rounded-md border border-warn/60 px-2.5 py-1 text-[11.5px] font-semibold text-warn hover:bg-warn/10"
                >
                  Gazetted
                </button>
              )}
              <button
                type="button"
                onClick={() => set(rows.filter((x) => x.date !== r.date))}
                aria-label={`Remove ${r.name}`}
                className="flex-none p-1 text-faint hover:text-bad"
              >
                <IconX size={12} />
              </button>
            </div>
          );
        })}
        {rows.length === 0 && <p className="px-4 py-4 text-center text-xs text-faint">No holidays listed yet.</p>}

        <div className="space-y-2.5 border-t border-line bg-raise px-4 py-3">
          <div className="flex flex-wrap items-center gap-1.5">
            <span className="mr-1 text-[10px] font-semibold uppercase tracking-wider text-faint">Kind</span>
            {(Object.keys(KIND_LABEL) as HolidayKind[]).map((k) => (
              <button
                key={k}
                type="button"
                aria-pressed={kind === k}
                onClick={() => setKind(k)}
                className={
                  "rounded-full border px-3 py-1 text-xs font-semibold " +
                  (kind === k ? "border-ink bg-ink text-panel" : "border-line2 text-mute hover:text-ink")
                }
              >
                {KIND_LABEL[k]}
              </button>
            ))}
          </div>
          <div className="flex flex-wrap items-end gap-2">
            <label className="flex flex-col gap-1">
              <span className="text-[10px] font-semibold uppercase tracking-wider text-faint">Date</span>
              <input type="date" value={date} onChange={(e) => setDate(e.target.value)} className={inputCls + " [color-scheme:dark]"} />
            </label>
            <label className="flex min-w-[180px] flex-1 flex-col gap-1">
              <span className="text-[10px] font-semibold uppercase tracking-wider text-faint">Name</span>
              <input
                value={name}
                onChange={(e) => setName(e.target.value)}
                onKeyDown={(e) => e.key === "Enter" && add()}
                placeholder={kind === "moon" ? "Idd ul-Fitr" : "Holiday name"}
                className={inputCls}
              />
            </label>
            <button
              type="button"
              onClick={add}
              disabled={!date || !name.trim()}
              className="flex items-center gap-1.5 rounded-lg bg-gold px-3.5 py-2 text-[12.5px] font-semibold text-[#191204] disabled:opacity-40"
            >
              <IconPlus size={13} /> Add
            </button>
          </div>
        </div>
      </div>

      <p className="text-[12px] leading-relaxed text-faint">
        {pending > 0
          ? `${pending === 1 ? "1 date waits" : `${pending} dates wait`} for the gazette. Expected days stay open in the app. `
          : ""}
        A Sunday holiday moves to Monday: add the Monday.
      </p>

      <div className="rounded-xl border border-line bg-panel p-4">
        <div className="mb-3 text-[12.5px] text-mute">
          {nextClose ? (
            <>
              Next closed weekday: <span className="font-semibold text-ink">{nextClose.name}</span>, {longDay(nextClose.date)}
            </>
          ) : (
            "No confirmed weekday closures ahead."
          )}
        </div>
        <div className="grid grid-cols-[52px_repeat(7,minmax(0,1fr))] gap-1 text-[10px] text-faint">
          <span />
          {["M", "T", "W", "T", "F", "S", "S"].map((d, i) => (
            <span key={i} className="text-center">
              {d}
            </span>
          ))}
          {weeks.map((w) => (
            <Week key={w.label} label={w.label} days={w.days} today={today} confirmed={confirmed} expected={expected} />
          ))}
        </div>
        <div className="mt-3 flex flex-wrap gap-4 text-[11px] text-mute">
          <Legend cls="bg-panel2" label="Open" />
          <Legend cls="ring-1 ring-inset ring-line" label="Weekend" />
          <Legend cls="bg-gold" label="Holiday" />
          <Legend cls="bg-panel2 ring-1 ring-inset ring-warn" label="Expected" />
          <Legend cls="ring-2 ring-inset ring-live" label="Today" />
        </div>
      </div>
    </div>
  );
}

function Week({
  label,
  days,
  today,
  confirmed,
  expected,
}: {
  label: string;
  days: { iso: string; n: number; weekend: boolean }[];
  today: string;
  confirmed: Map<string, string>;
  expected: Map<string, string>;
}) {
  return (
    <>
      <span className="self-center">{label}</span>
      {days.map((d) => {
        const hol = confirmed.get(d.iso);
        const exp = expected.get(d.iso);
        const closedWeekday = hol && !d.weekend;
        const cls = [
          "grid h-6 place-items-center rounded font-mono text-[10px]",
          closedWeekday ? "bg-gold font-semibold text-[#191204]" : d.weekend ? "ring-1 ring-inset ring-line text-faint" : "bg-panel2 text-mute",
          exp && !d.weekend && !hol ? "ring-1 ring-inset ring-warn" : "",
          d.iso === today ? "ring-2 ring-inset ring-live" : "",
          d.iso < today ? "opacity-40" : "",
        ].join(" ");
        const title = hol
          ? `${hol}${d.weekend ? ", on a weekend" : ", closed"}`
          : exp
            ? `${exp}, expected, still open`
            : d.weekend
              ? "Weekend"
              : "Open";
        return (
          <span key={d.iso} className={cls} title={title}>
            {d.n}
          </span>
        );
      })}
    </>
  );
}

function Legend({ cls, label }: { cls: string; label: string }) {
  return (
    <span className="flex items-center gap-1.5">
      <span className={"h-2.5 w-2.5 rounded-sm " + cls} />
      {label}
    </span>
  );
}
