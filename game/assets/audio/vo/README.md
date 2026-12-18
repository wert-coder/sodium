# Mission and story voice cues

Mission JSON and `game/data/story/act1.json` name a logical voice cue on each dialogue line.
`MissionManager` and `StoryDirector` try `<cue>.wav`, then `<cue>.ogg`, in this folder. When
neither file exists, the line stays a subtitle and nothing plays, so mission and story content
works before recording.

Cue names are lowercase identifiers. Mission cues combine the speaker, contract, and beat, for
example `rosa_first_job_start` or `kade_heavy_weather_deliver`. Story cues use the `story_*` prefix
(`story_act1_ch1_open` … `story_act1_ch3_closing_book`, plus `story_act1_complete` for the
epilogue), sixteen distinct cues for act 1. Keep the cue name in the JSON and the file name in
sync; the schema rejects anything that is not a lowercase identifier.

Recorded lines must be original or CC0, and the `.import` sidecars belong in the repository with
the audio files. Missions and story act 1 ship text-only on purpose: these cues are the placeholder
contract for the VO pass.
