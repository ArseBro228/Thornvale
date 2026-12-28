// TEST_DB_AT (scripts/test-db.mjs) runs the server at another moment: this process goes along. helpers.mjs brings it; a test file
// that opens its own connections and looks at the clock imports it by itself.
const shift = Number(process.env.TEST_DB_SHIFT ?? 0);
if (shift) {
  const Real = Date;
  globalThis.Date = class extends Real {
    constructor(...args) { super(...(args.length ? args : [Real.now() + shift])); }
    static now() { return Real.now() + shift; }
  };
}
