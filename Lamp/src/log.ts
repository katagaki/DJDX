type Fields = Record<string, unknown>;

function errorFields(error: unknown): Fields {
  if (error instanceof Error) return { error: error.message, errorName: error.name, stack: error.stack };
  return { error: String(error) };
}

export const log = {
  info(event: string, fields: Fields = {}): void {
    console.log(JSON.stringify({ level: "info", event, ...fields }));
  },
  warn(event: string, fields: Fields = {}): void {
    console.warn(JSON.stringify({ level: "warn", event, ...fields }));
  },
  error(event: string, error: unknown, fields: Fields = {}): void {
    console.error(JSON.stringify({ level: "error", event, ...fields, ...errorFields(error) }));
  },
};
