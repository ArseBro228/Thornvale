-- 0119_balance_pass.sql  (v0.17.3)
-- Balance pass across all 8 classes after the Necromancer, Druid and Bard (0117-0118).
-- Measured with level-30 simulations (all 80 specializations vs 4 normal monsters and 3 bosses,
-- and a 16-subclass duel matrix). All numbers are tuning guesses from those sims.
-- Re-runnable: every statement sets absolute values.

-- 1) Fragile burst specializations: their first mastery gains some HP and lifesteal,
--    so they can survive a boss fight (several were at 0-20% solo boss wins).
update public.masteries set effects = '{"crit": 0.08, "hp_pct": 0.10, "crit_dmg": 0.3, "lifesteal": 0.06}'::jsonb where id = 'm_edge_of_the_master'; -- blademaster (was {"crit": 0.08, "crit_dmg": 0.3})
update public.masteries set effects = '{"dodge": 0.04, "hp_pct": 0.06, "lifesteal": 0.04, "double_strike": 0.12}'::jsonb where id = 'm_blade_dancer'; -- bladesinger (was {"dodge": 0.04, "double_strike": 0.12})
update public.masteries set effects = '{"crit": 0.03, "hp_pct": 0.06, "lifesteal": 0.04, "skill_pct": 0.25}'::jsonb where id = 'm_noisemaker'; -- dissonant (was {"crit": 0.03, "skill_pct": 0.25})
update public.masteries set effects = '{"dodge": 0.04, "hp_pct": 0.06, "weaken": 0.15, "lifesteal": 0.04}'::jsonb where id = 'm_charmer'; -- enchanter (was {"dodge": 0.04, "weaken": 0.15})
update public.masteries set effects = '{"spen": 0.06, "hp_pct": 0.10, "boss_pct": 0.3, "lifesteal": 0.06}'::jsonb where id = 'm_banisher'; -- exorcist (was {"spen": 0.06, "boss_pct": 0.3})
update public.masteries set effects = '{"hp_pct": 0.06, "atk_pct": 0.1, "boss_pct": 0.35, "lifesteal": 0.04}'::jsonb where id = 'm_slayer_of_kings'; -- giantslayer (was {"atk_pct": 0.1, "boss_pct": 0.35})
update public.masteries set effects = '{"hp_pct": 0.10, "boss_pct": 0.3, "gold_pct": 0.25, "lifesteal": 0.06}'::jsonb where id = 'm_bounty_board'; -- headhunter (was {"boss_pct": 0.3, "gold_pct": 0.25})
update public.masteries set effects = '{"hp_pct": 0.11, "lifesteal": 0.04, "heal_power": 0.4}'::jsonb where id = 'm_hearthkeeper'; -- hearthsinger (was {"hp_pct": 0.05, "heal_power": 0.4})
update public.masteries set effects = '{"hp_pct": 0.06, "boss_pct": 0.15, "lifesteal": 0.04, "spell_pct": 0.3}'::jsonb where id = 'm_witchfinder'; -- inquisitor (was {"boss_pct": 0.15, "spell_pct": 0.3})
update public.masteries set effects = '{"hp_pct": 0.06, "unarmed": 0.5, "lifesteal": 0.04, "double_strike": 0.1}'::jsonb where id = 'm_fists_of_fury'; -- iron_fist (was {"unarmed": 0.5, "double_strike": 0.1})
update public.masteries set effects = '{"pen": 0.08, "hp_pct": 0.10, "boss_pct": 0.2, "lifesteal": 0.05}'::jsonb where id = 'm_siege_archer'; -- ironshot (was {"pen": 0.08, "boss_pct": 0.2})
update public.masteries set effects = '{"crit": 0.07, "hp_pct": 0.08, "crit_dmg": 0.2, "lifesteal": 0.05}'::jsonb where id = 'm_lucky_fool'; -- jester (was {"crit": 0.07, "crit_dmg": 0.2})
update public.masteries set effects = '{"spen": 0.06, "hp_pct": 0.08, "lifesteal": 0.04, "spell_pct": 0.2}'::jsonb where id = 'm_master_of_elements'; -- prismatist (was {"spen": 0.06, "spell_pct": 0.2})
update public.masteries set effects = '{"crit": 0.05, "hp_pct": 0.10, "lifesteal": 0.06, "skill_pct": 0.3}'::jsonb where id = 'm_hand_of_ending'; -- shadow_palm (was {"crit": 0.05, "skill_pct": 0.3})
update public.masteries set effects = '{"dodge": 0.12, "hp_pct": 0.08, "lifesteal": 0.05, "double_strike": 0.12}'::jsonb where id = 'm_shadow_dancer'; -- shadowstalker (was {"dodge": 0.12, "double_strike": 0.12})
update public.masteries set effects = '{"crit": 0.1, "hp_pct": 0.10, "lifesteal": 0.05, "skill_pct": 0.2}'::jsonb where id = 'm_hawkeye'; -- sharpshooter (was {"crit": 0.1, "skill_pct": 0.2})
update public.masteries set effects = '{"hp_pct": 0.08, "res_all": 0.05, "lifesteal": 0.05, "skill_pct": 0.3}'::jsonb where id = 'm_runed_quiver'; -- spellfletcher (was {"res_all": 0.05, "skill_pct": 0.3})
update public.masteries set effects = '{"hp_pct": 0.10, "mregen": 0.02, "lifesteal": 0.05, "spell_pct": 0.25}'::jsonb where id = 'm_astronomer'; -- starcaller (was {"mregen": 0.02, "spell_pct": 0.25})
update public.masteries set effects = '{"hp_pct": 0.10, "lifesteal": 0.06, "skill_pct": 0.15, "double_strike": 0.12}'::jsonb where id = 'm_endless_chain'; -- thunder_leg (was {"skill_pct": 0.15, "double_strike": 0.12})
update public.masteries set effects = '{"hp_pct": 0.08, "crit_dmg": 0.2, "lifesteal": 0.05, "skill_pct": 0.25}'::jsonb where id = 'm_bloodletter'; -- tiger_claw (was {"crit_dmg": 0.2, "skill_pct": 0.25})
update public.masteries set effects = '{"hp_pct": 0.08, "weaken": 0.08, "lifesteal": 0.05, "skill_pct": 0.3}'::jsonb where id = 'm_plague_doctor'; -- venomfang (was {"weaken": 0.08, "skill_pct": 0.3})
update public.masteries set effects = '{"hp_pct": 0.06, "atk_pct": 0.15, "lifesteal": 0.04, "skill_pct": 0.1}'::jsonb where id = 'm_warsinger'; -- warchanter (was {"atk_pct": 0.15, "skill_pct": 0.1})
update public.masteries set effects = '{"dodge": 0.05, "hp_pct": 0.10, "lifesteal": 0.06, "double_strike": 0.25}'::jsonb where id = 'm_hurricane_soul'; -- windrunner (was {"dodge": 0.05, "double_strike": 0.25})

-- 2) Emberwright was the strongest spec in PvE and in duels: Wildfire Soul crit damage 40% -> 25%.
update public.masteries set effects = '{"crit": 0.08, "crit_dmg": 0.25}'::jsonb where id = 'm_wildfire_soul';

-- 3) Stalker was the weakest subclass in normal fights and duels: damage +4% -> +10%, HP 0 -> +6%.
update public.class_roles set effects = '{"dodge": 0.08, "speed": 0.15, "double": 0.05, "hp_pct": 0.06, "dmg_pct": 0.10}'::jsonb where id = 'stalker';

-- 4) Duel HP by subclass (PvP ring only).
create or replace function public.pvp_role_hp(p_role text) returns numeric language sql immutable as $$
  select case p_role when 'guardian' then 0.6 when 'stalker' then 2.0 when 'shepherd' then 1.6 when 'sage' then 1.5
                     when 'purifier' then 1.3 when 'bonelord' then 2.6 when 'plaguebringer' then 1.9
                     when 'skald' then 1.15 when 'trickster' then 1.5 when 'wildshaper' then 0.8 when 'grovewarden' then 0.9
                     when 'elementalist' then 0.8 else 1 end
$$;
