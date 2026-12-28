// A server error as text in the player's language (use for every failed call). Apart from the lines of a fight (logtext.svelte.ts),
// because the start page needs only this.
import { __t, trServer } from './i18n/index.svelte';
import { errorText, innerTrouble, lineTrouble } from './textcodes';

export const errText = (e: unknown) => {
  switch (lineTrouble(e)) {     // v0.39.8: not "TypeError: Failed to fetch"
    case 'off': return __t('No connection to the server. Try again in a moment.');
    case 'login': return __t('Your login could not be checked. Try again in a moment, or reload the game.');
    case 'many': return __t('Too many requests. Wait a little and try again.');
    case 'busy': return __t('The server is busy. Try again in a moment.');
    default: return innerTrouble(e) ? __t('Something went wrong on the server, and nothing was changed. The administration has been told.')
      : trServer(errorText(e, (s, args) => __t(s, args), (s) => trServer(s)));
  }
};
