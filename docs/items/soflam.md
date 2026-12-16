# SOFLAM (`SOFLAM`)

Binding project memory for this subject: user decisions, verbatim-copy rules, engine facts and bench cases. Read it before changing the subject and record new decisions here as rules, not history.

## Design and rules

- SOFLAM's lock-on warning (`SOUND_DR_REMOTE_WARNING`) plays once when its reticle appears; through capability-checked `MC_PRE_SFX_PLAY` it cancels the vanilla rocket/Epic Fetus bomb replay of that warning from the reticle until its own detonation bomb has exploded, and logs each cancelled or other sound during a strike under debug mode.
