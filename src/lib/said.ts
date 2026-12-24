/** v0.39.4: what somebody says, in quotation marks. Texts that bring their own (a line of speech and what happens around it) stay as they are. */
export const said = (text: string): string => (/["“”«»„]/.test(text) ? text : `“${text}”`);
