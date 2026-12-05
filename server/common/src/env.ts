/** Reads an environment variable, treating "" the same as unset. */
export function env(name: string, fallback = ""): string {
  const value = process.env[name];
  return value === undefined || value.trim() === "" ? fallback : value.trim();
}

export function envInt(name: string, fallback: number): number {
  const parsed = Number.parseInt(env(name), 10);
  return Number.isFinite(parsed) ? parsed : fallback;
}

export function envFlag(name: string): boolean {
  return ["1", "true", "yes", "on"].includes(env(name).toLowerCase());
}
