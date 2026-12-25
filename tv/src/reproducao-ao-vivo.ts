import type { Sessao, Fluxo } from './jf.ts';
import type { Canal } from './nucleo/canais.ts';
import type { Pedido, Plano } from './reproducao.ts';
import { infoReproducao, pedir, urlServidor } from '@site/api/jellyfin.ts';
import { idAparelho } from '@site/api/contas.ts';
import { extensao, perfilTv } from './nucleo/player.ts';
import { temTv } from './canais-api.ts';
interface FonteAoVivo {
  Id: string; Container?: string; TranscodingUrl?: string; DirectStreamUrl?: string; SupportsDirectPlay?: boolean;
  RequiresOpening?: boolean; OpenToken?: string; LiveStreamId?: string; MediaStreams?: Fluxo[];
  DefaultAudioStreamIndex?: number; DefaultSubtitleStreamIndex?: number;
}
// O Jellyfin lê o liveStreamId da URL (no corpo responde 400 e o stream fica aberto até expirar; visto em 14/12).
export const fecharStream = (s: Sessao, id: string) => pedir(s, 'POST', '/LiveStreams/Close?liveStreamId=' + encodeURIComponent(id), undefined, true).catch(() => undefined);
export async function planejarAoVivo(s: Sessao, c: Canal, p: Pedido): Promise<Plano> {
  if (!temTv(s)) throw new Error('Sem acesso à TV ao vivo.');
  const perfil = perfilTv();
  const info = await infoReproducao(s, c.Id, { DeviceProfile: perfil, AutoOpenLiveStream: true,
    MaxStreamingBitrate: 140_000_000, EnableDirectPlay: !p.semDireto, EnableDirectStream: true, EnableTranscoding: true,
    AudioStreamIndex: p.audio, SubtitleStreamIndex: p.gravar ?? -1 });
  let f: FonteAoVivo | undefined = info.MediaSources?.[0];
  let handle = f?.LiveStreamId;
  try {
    if (info.ErrorCode) throw new Error('PlaybackInfo: ' + info.ErrorCode);
    if (!f) throw new Error('Canal sem stream.');
    // Com AutoOpenLiveStream o Jellyfin já abre: volta LiveStreamId (e TranscodingUrl), RequiresOpening ainda true e sem
    // OpenToken (sonda de 14/12). Só abre de novo quando o stream não veio aberto.
    if (f.RequiresOpening && !f.LiveStreamId) {
      if (!f.OpenToken) throw new Error('O servidor não enviou o OpenToken.');
      const r = await pedir(s, 'POST', '/LiveStreams/Open', { OpenToken: f.OpenToken, ItemId: c.Id, UserId: s.usuarioId,
        PlaySessionId: info.PlaySessionId, DeviceProfile: perfil, EnableDirectPlay: !p.semDireto, EnableDirectStream: true,
        AudioStreamIndex: p.audio, SubtitleStreamIndex: p.gravar ?? -1 });
      const aberto = await r.json() as { MediaSource?: FonteAoVivo };
      if (!aberto.MediaSource) throw new Error('O servidor não abriu o stream.');
      f = aberto.MediaSource; handle = f.LiveStreamId || handle;
    }
    const hls = !!f.TranscodingUrl;
    let url: string;
    if (hls) url = urlServidor(s, f.TranscodingUrl!);
    else if (f.DirectStreamUrl) url = urlServidor(s, f.DirectStreamUrl);
    else if (f.SupportsDirectPlay && !p.semDireto) url = `${s.servidor}/Videos/${encodeURIComponent(c.Id)}/stream.${extensao(f.Container)}?static=true&MediaSourceId=${encodeURIComponent(f.Id)}&LiveStreamId=${encodeURIComponent(handle || '')}&PlaySessionId=${encodeURIComponent(info.PlaySessionId)}&DeviceId=${idAparelho()}&api_key=${encodeURIComponent(s.token)}`;
    else throw new Error('O servidor não ofereceu um stream compatível.');
    return { item: { ...c, Type: 'TvChannel' }, fonteId: f.Id, sessaoReproducao: info.PlaySessionId, url,
      tipo: hls ? 'hls' : 'direto', metodo: hls ? 'Transcode' : 'DirectPlay', como: 'TV ao vivo', duracao: 0,
      fluxos: f.MediaStreams || [], anexos: [], gravada: p.gravar ?? -1, audio: p.audio,
      audioPadrao: f.DefaultAudioStreamIndex, legendaPadrao: f.DefaultSubtitleStreamIndex, aoVivo: { canal: c, liveStreamId: handle } };
  } catch (e) { if (handle) await fecharStream(s, handle); throw e; }
}
