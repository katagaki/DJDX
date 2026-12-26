export type EncodableCBOR = string | Uint8Array | EncodableCBOR[] | Map<string, EncodableCBOR>;

export function encodeCBOR(value: EncodableCBOR): Uint8Array {
  const out: number[] = [];

  const head = (major: number, length: number) => {
    if (length < 24) out.push((major << 5) | length);
    else if (length < 0x100) out.push((major << 5) | 24, length);
    else out.push((major << 5) | 25, length >> 8, length & 0xff);
  };

  const write = (item: EncodableCBOR) => {
    if (item instanceof Uint8Array) {
      head(2, item.length);
      out.push(...item);
    } else if (typeof item === "string") {
      const bytes = new TextEncoder().encode(item);
      head(3, bytes.length);
      out.push(...bytes);
    } else if (Array.isArray(item)) {
      head(4, item.length);
      item.forEach(write);
    } else {
      head(5, item.size);
      for (const [key, entry] of item) {
        write(key);
        write(entry);
      }
    }
  };

  write(value);
  return new Uint8Array(out);
}
