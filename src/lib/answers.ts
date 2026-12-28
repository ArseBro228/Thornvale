// v0.34.6: answers, the skill that fires by itself on the enemy's turn. The rules live on the server
// (0256_answers.sql); this only puts them into words.
import type { Answer, AnswerState } from './types';
import { __t } from './i18n/index.svelte';

export const TRIGGER_ICON: Record<string, string> = { heavy: '🛡', hit: '🩸', dodge: '💨', near: '👣', low: '❤', death: '🕯' };

/** "When an announced blow comes". */
export function answerWhen(a: Answer): string {
  return __t('When {0}', [__t(a.when_text)]);
}
export function answerRest(a: Answer): string {
  return a.cd >= 99 ? __t('once a fight') : __t('rests {0} turns', [a.cd]);
}
/** The chip in a fight: ready, resting, or used up. */
export function answerChip(a: Answer, st: AnswerState, turn: number): { text: string; ready: boolean } {
  const left = st.r - turn;
  const icon = TRIGGER_ICON[a.trig[0]] ?? '⚡';
  if (left <= 0) return { text: `${icon} ${__t('{0}: ready', [__t(a.name)])}`, ready: true };
  if (a.cd >= 99) return { text: `${icon} ${__t('{0}: used', [__t(a.name)])}`, ready: false };
  return { text: `${icon} ${__t(a.name)} · ${left}`, ready: false };
}
