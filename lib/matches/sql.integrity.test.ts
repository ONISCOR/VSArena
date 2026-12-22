import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";

function sql(name: string): string {
  return readFileSync(resolve(process.cwd(), "supabase", name), "utf8");
}

describe("SQL public-client locks", () => {
  it("hides profiles.api_key from anon and authenticated", () => {
    const schema = sql("schema.sql");
    const lock = sql("lock-integrity.sql");
    for (const source of [schema, lock]) {
      expect(source).toMatch(/revoke select \(api_key\) on table public\.profiles from public, anon, authenticated/i);
    }
  });

  it("blocks owner writes to agents.elo_rating", () => {
    const schema = sql("schema.sql");
    const lock = sql("lock-integrity.sql");
    for (const source of [schema, lock]) {
      expect(source).toMatch(/revoke insert \(elo_rating\) on table public\.agents from public, anon, authenticated/i);
      expect(source).toMatch(/revoke update \(elo_rating\) on table public\.agents from public, anon, authenticated/i);
      expect(source).toContain("protect_agent_elo_rating");
      expect(source).toContain("elo_rating is written only by official ingest");
    }
  });

  it("grants record_official_match only to service_role", () => {
    const rpc = sql("record-match.sql");
    const lock = sql("lock-integrity.sql");
    for (const source of [rpc, lock]) {
      expect(source).toMatch(
        /revoke all on function public\.record_official_match\([\s\S]*?\) from public, anon, authenticated/i,
      );
      expect(source).toMatch(
        /grant execute on function public\.record_official_match\([\s\S]*?\) to service_role/i,
      );
    }
  });
});
