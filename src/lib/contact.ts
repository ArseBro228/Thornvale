/** v0.40.0: where players reach the makers: the public invite to the Discord server. The only place it is written down. */
export const DISCORD = 'https://discord.gg/zk7c7DFPXj';

/** v0.40.2: the pages about the player's data and the rules (public/*.html), in Ukrainian or English. */
export const legal = (page: 'privacy' | 'terms', lang: string) => `/${page}${/^(uk|ua)/i.test(lang) ? '-uk' : ''}`;
