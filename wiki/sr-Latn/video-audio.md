# Video i audio

Podmeniji Video i Audio, `v` i `a` u meniju.

## Enkoderi <a id="encoders"></a>

| Enkoder                                 | Radi na | Kvalitet         | Preset     | Dobar za                                                            |
|-----------------------------------------|---------|------------------|------------|---------------------------------------------------------------------|
| `av1`                                   | CPU     | `35`             | `4`        | Najmanje datoteke, najbolji kvalitet, široko podržan. Podrazumevan. |
| `aom_av1`                               | CPU     | `32`             | `5`        | Čuva HDR10+, mnogo sporiji.                                         |
| `h265`                                  | CPU     | `20`             | `slower`   | Balans veličine, kvaliteta i brzine.                                |
| `h264`                                  | CPU     | `20`             | `slower`   | Samo kompatibilnost, daleko manje efikasan.                         |
| `nv_av1`                                | Nvidia  | `25`             | `p7`       | AV1 mnogo brže, veće datoteke.                                      |
| `nv_h265`                               | Nvidia  | `20`             | `p7`       | H265 mnogo brže, veće datoteke.                                     |
| `nv_h264`                               | Nvidia  | `20`             | `p7`       | H264 mnogo brže, veće datoteke.                                     |
| `amd_av1`, `amd_h265`, `amd_h264`       | AMD     | `25`, `20`, `20` | `quality`  | Isto, na AMD-u.                                                     |
| `intel_av1`, `intel_h265`, `intel_h264` | Intel   | `25`, `20`, `20` | `veryslow` | Isto, na Intelu.                                                    |

Kvalitet i Preset u tabeli su preporučeni, izbor enkodera ih postavlja.<br>
Lista ima samo ono što mogu ovaj računar i vaši uključeni [uređaji](devices.md), pored onog što može samo drugi uređaj piše njegovo ime.<br>
Bez tachytome demona ima sve.

| Opcija           | Radi                                                                                                                                                                                                                   |
|------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Kvalitet         | Manje je bolji kvalitet i veća datoteka, `0`-`63` za AV1, `0`-`51` za ostale, `amd_av1` i `intel_av1`, Intel počinje od `1`.                                                                                           |
| Preset           | Više truda je sporije, ali manje pri istom kvalitetu.<br>`av1` `0`-`13`, `aom_av1` `0`-`6`, `h265`/`h264` `placebo`-`ultrafast`, `nv_` `p7`-`p1`, `amd_` `quality`/`balanced`/`speed`, `intel_` `veryslow`-`veryfast`. |
| FPS              | Prazno zadržava izvorni, promenljivi FPS ostaje promenljiv.                                                                                                                                                            |
| Ključni frejmovi | Najveći razmak između ključnih frejmova, npr. `120` frejmova ili `2s`.<br>Kraći brže premotava, ali pravi veće datoteke, prazno prati izvor, ili podrazumevano enkodera ispod sekunde.                                 |

## Rezovi <a id="cuts"></a>

| Opcija           | Radi                                                                                                                                                                                                                  |
|------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Precizan rez     | Seče tačno na frejmu, do milisekunde bilo koliko daleko. Podrazumevano uključen, ostavite ga.                                                                                                                         |
| Rez bez gubitaka | Kopira bez ponovnog enkodiranja, trenutno i netaknuto, ali veće datoteke.<br>Isključuje Precizan rez, [Rezoluciju](resolution.md) i [Efekte](effects.md), miksevi se i dalje enkodiraju, zanemaruje Ključne frejmove. |

## Audio <a id="audio"></a>

`copy`, podrazumevano, `opus`, `aac`, `mp3`, `flac`, `vorbis` i `pcm`.

- Sve osim `copy` ponovo enkodira svaku zadržanu traku.
- `copy` ponovo enkodira samo kad mora, za [efekte](effects.md), [mikseve](tracks.md), postavljen protok ili [kontejner](containers.md) koji ne može da drži kodek, zadržavajući kodek gde može.
- Protok, npr. `128k`, ponovo enkodira svaku zadržanu traku.<br>
  Prazno zadržava izvorni kad kodek ostaje, inače najbolji: 256k po kanalu za Opus i AAC, 320k za MP3, kvalitet 10 za Vorbis.<br>
  FLAC i PCM ga zanemaruju, izvori bez gubitaka se ne enkodiraju ponovo samo zbog njega.
