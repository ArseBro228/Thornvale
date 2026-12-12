// v0.19.0 no hard caps: the same curves as the server (public.soft_up / soft_log / soft_half).

/** Linear up to k, then climbs toward 1 (100%) but never reaches it. */
export function softUp(x: number, k: number): number {
  if (!(x > k)) return x;
  return 1 - ((1 - k) * (1 - k)) / (1 - k + (x - k));
}

/** Linear up to k, then keeps growing forever, more slowly. */
export function softLog(x: number, k: number): number {
  if (!(x > k) || k <= 0) return x;
  return k + k * Math.log(1 + (Math.min(x, 1e12) - k) / k);
}

/** Linear up to k, then half value. */
export function softHalf(x: number, k: number): number {
  return x > k ? k + (x - k) * 0.5 : x;
}
