# Mission voice cues

Mission JSON names a logical voice cue on each dialogue line. `MissionManager` tries
`<cue>.wav`, then `<cue>.ogg`, in this folder. When neither file exists, the line stays a subtitle
and nothing plays, so the mission content works before recording.

Cue names are lowercase identifiers that combine the speaker, contract, and beat, for example
`rosa_first_job_start` or `kade_heavy_weather_deliver`. Keep the cue name in the mission JSON and
the file name in sync; the schema rejects anything that is not a lowercase identifier.

Recorded lines must be original or CC0, and the `.import` sidecars belong in the repository with
the audio files. The 0.5 arc ships text-only on purpose: these cues are the placeholder contract
for the VO pass.
