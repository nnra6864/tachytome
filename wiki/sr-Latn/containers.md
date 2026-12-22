# Kontejneri

Podrazumevano je `container=mkv`, on drži najviše.<br>
Prazno koristi izvorni, ekstenzija upisana u [Putanji](path.md) pobeđuje za taj render, npr. `clip.mp4`.

Sve što bi render izgubio se navodi u jednom dijalogu pre nego što ode u red, `y` ili Enter ipak renderuje, `n` ili Esc otkazuje.<br>
Ispod su kontejneri koji bi sve zadržali.<br>
Menjanje putanje rendera iz reda na drugi kontejner pita isto.<br>
Tu je i HDR10+ koji enkoder izbacuje, samo `aom_av1` ga zadržava, dijalog nudi prelazak na njega ili renderovanje njime jednom.

## Šta drže <a id="what-they-hold"></a>

| Kontejner    | Video          | Audio koji ne drži postaje | Titlovi    | Ostalo                           |
|--------------|----------------|----------------------------|------------|----------------------------------|
| `mkv`        | Bilo šta       | -                          | Bilo šta   | Prilozi, npr. fontovi, timecode. |
| `mp4`        | Bilo šta       | -                          | `mov_text` | Timecode, GoPro telemetrija.     |
| `mov`        | H264, H265     | AAC                        | `mov_text` | Timecode, GoPro telemetrija.     |
| `m4v`        | H264           | AAC                        | `mov_text` |                                  |
| `webm`       | AV1, VP9, VP8  | Opus                       | WebVTT     | Timecode.                        |
| `wmv`        | H264, AV1, VP9 | AAC                        | Nijedni    |                                  |
| `avi`, `flv` | Bilo šta       | AAC                        | Nijedni    |                                  |
| `ts`         | Bilo šta       | -                          | Samo DVB   |                                  |

- Stilizovani ASS/SSA titlovi gube fontove, boje i pozicije u `mov_text` i WebVTT, slikovni kao PGS se izostavljaju.
- `mov_text` titlovi iz `mp4` i `mov` postaju SRT u `mkv`.
- Linija titla koja traje posle Mark Out se tu završava, ona koja se već prikazuje na Mark In se izostavlja.
- Prilozi idu samo u `mkv`.
- Timecode koji telefoni i kamere upisuju ostaje u `mkv`, `mp4`, `mov` i `webm`.
- Ostale trake podataka ffmpeg ne može da kopira i izostavljaju se.
- Slike omota koje kontejner ne može da drži se izostavljaju.
- Video koji kontejner ne može da drži zaustavlja render pre nego što ode u red, isto i enkoder koji vaš FFmpeg nema.
- `flv` drži Opus, FLAC i AC3 tek od FFmpeg 8, stariji dobijaju AAC.

## Samo audio <a id="audio-only"></a>

Završite putanju audio ekstenzijom, npr. `clip.opus`, video i titlovi se izbacuju.

| Format                              | Drži                                             |
|-------------------------------------|--------------------------------------------------|
| `mka`, `ogg`, `oga`, `m4a`          | Svaku zadržanu traku.                            |
| `opus`, `mp3`, `aac`, `flac`, `wav` | Jednu traku, prvi miks, ili prvu zadržanu traku. |

- Sa `copy` zvuk se kopira kad format može da ga drži, inače dobija kodek formata, npr. Opus za `.opus`, AAC za `.m4a`.
- Format pobeđuje i Audio enkoder koji ne može da drži, `mp3` sa `clip.opus` daje Opus.
- Zvuk se ponovo enkodira samo kad mora, vidi [Video i audio](video-audio.md#audio).
- Izbacivanje svih video traka u [Trakama](tracks.md) menja podrazumevano ime na audio format, pa se ništa ne enkodira ponovo samo da bi stalo.<br>
  Jedna traka koristi svoj, npr. `.opus`, `.m4a`, `.flac`, više njih `.mka`.
