// What the next release changes on purpose: npm run test:golden does not count these differences. Every rule says why.
//   { in: 'get_my_state' (the function or the table, or a list, or a RegExp), path: /^stats\.crit/ (where in the answer), kind: 'new' (or gone, order, refused, other), scenario: 'fights' (or a list), why: '…' }
// All parts but `why` may be left out. Empty the list when the release is out: then "before" has these changes too.
export default [];
