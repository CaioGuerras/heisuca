/* Rotas do app: Entrada → Início (base, sempre montado) + pilha de telas (rotas.ts). Toda tela aberta fica montada por
   baixo da de cima (oculta) para o foco sobreviver à volta. O Voltar é sempre a pilha única (teclado.ts): cada tela
   empilha o próprio fechar; com a pilha vazia, o Início volta ao começo e depois abre o popup de sair. */
import { useEffect, useRef, useState } from 'preact/hooks';
import type { Fileira, Sessao } from './jf.ts';
import { esquecer, fileiras as buscarFileiras, lembrarPerfil, quandoExpirar, sair, sessaoGuardada, sondarServidor, usarPerfil } from './jf.ts';
import { aberturaAtiva, avisoAbertura, esperarNome, fecharAbertura } from './abertura.ts';
import { esperaNovaTentativa } from './nucleo/abertura.ts';
import { AberturaAviso } from './comp/abertura-aviso.tsx';
import { criarRotas, type Aberta, type Rota } from './rotas.ts';
import { Entrada } from './telas/entrada.tsx';
import { Canais } from './telas/canais.tsx';
import { conferirTv } from './canais-api.ts';
import { Inicio } from './telas/inicio.tsx';
import { Player } from './telas/player.tsx';
import { Medidas } from './telas/medidas.tsx';
import { memoriaFoco } from './telas/casca.tsx';
import { Ajustes } from './telas/ajustes.tsx';
import { Titulo } from './telas/titulo.tsx';
import { Biblioteca } from './telas/biblioteca.tsx';
import { Busca } from './telas/busca.tsx';
import { Servidores } from './telas/servidores.tsx';
import { Perfis } from './telas/perfis.tsx';
import { EstadoTela, Esqueleto } from './comp/estado.tsx';
import { RoteiroQuadro } from './comp/roteiro.tsx';
import { anotar } from './medidas.ts';
import { cartaoEscolhido, limparSmartHub, publicarSmartHub } from './smarthub.ts';
import type { AlvoHub } from './nucleo/smarthub.ts';

export function App() {
  const [sessao, setSessao] = useState<Sessao | null>(() => sessaoGuardada());
  const [dados, setDados] = useState<Fileira[] | null>(null);
  const [erro, setErro] = useState('');
  // abertura (login salvo): estado do servidor por cima da cena; recarga = "Tentar de novo"
  const [aviso, setAviso] = useState<'offline' | 'erro' | null>(null);
  const [recarga, setRecarga] = useState(0);
  const rotas = useRef(criarRotas());
  const seq = useRef(0);
  const [pilha, setPilha] = useState<readonly Aberta[]>([]);
  const sessaoViva = useRef(sessao);
  sessaoViva.current = sessao;
  const dadosVivos = useRef(dados);
  dadosVivos.current = dados;
  const hub = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const tv = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const [, setTvAoVivo] = useState(false);   // só para redesenhar o menu quando a resposta muda; quem guarda é canais-api

  // cartão do Smart Hub que abriu o app: vira o título dele assim que o Início carregar
  const [hubInicial] = useState<AlvoHub | null>(() => cartaoEscolhido());
  const alvoHub = useRef(hubInicial);
  const abrirAlvo = (a: AlvoHub) => abrir({ tela: 'titulo', chave: a.id, nome: a.nome, tipo: a.tipo });

  const abrir = (r: Rota) => { if (rotas.current.abrir({ ...r, n: ++seq.current } as Aberta)) setPilha(rotas.current.lista); };
  const fechar = () => { if (rotas.current.fechar()) setPilha(rotas.current.lista); };
  const limpar = () => { rotas.current.limpar(); memoriaFoco.limpar(); setPilha(rotas.current.lista); };

  // 401 em qualquer pedido (token revogado no servidor): volta para a Entrada com o servidor já preenchido.
  // Só vale o 401 da sessão em uso (um pedido atrasado da sessão anterior não derruba a nova), e sem logout no
  // servidor: o token já morreu lá, e o POST /Sessions/Logout daria outro 401 e outro aviso, em ciclo.
  useEffect(() => {
    quandoExpirar((origem) => {
      const atual = sessaoViva.current;
      if (!atual || origem.servidor !== atual.servidor || origem.token !== atual.token) return;
      expirou(atual);
    });
    return () => quandoExpirar(null);
  }, []);

  /** Token morto (401 em qualquer pedido ou na sonda da abertura): esquece a sessão e volta para a Entrada. */
  function expirou(atual: Sessao) {
    sessaoViva.current = null;
    esquecer(atual); limpar(); setSessao(null); setDados(null); setAviso(null); avisoAbertura(null); limparSmartHub();
  }

  // Com a abertura na tela (login salvo), primeiro a sonda do servidor: sem conexão ou erro aparecem por cima da cena
  // (DESIGN.md seção 6); token recusado volta para a Entrada. A Início só monta com o nome HEISUCA assentado, e aí
  // a cena dissolve por cima dela. Sem sessão, a cena dissolve para a Entrada.
  useEffect(() => {
    if (!sessao) { void fecharAbertura(); return; }
    let vivo = true;
    let tentativa = 0;
    let espera: ReturnType<typeof setTimeout> | undefined;
    setDados(null); setErro('');
    const t0 = performance.now();
    const carregar = () => buscarFileiras(sessao).then(async (f) => {
      if (!vivo) return;
      anotar('grade.carregou_ms', { ms: Math.round(performance.now() - t0), cartoes: f.map(x => x.itens.length).join(',') });
      const [, aoVivo] = await Promise.all([esperarNome(), conferirTv(sessao)]);
      if (!vivo) return;
      setTvAoVivo(aoVivo);
      setDados(f);
      void fecharAbertura();
      const a = alvoHub.current;
      alvoHub.current = null;
      if (a) abrirAlvo(a);
      hub.current = setTimeout(() => { void publicarSmartHub(sessao); }, 4000);
      // a sonda da TV ao vivo pode ter falhado só por rede: pergunta de novo (resposta firme já guardada não gera pedido)
      tv.current = setTimeout(() => { void conferirTv(sessao).then(ok => { if (vivo) setTvAoVivo(ok); }); }, 15000);
    }, () => {
      if (!vivo) return;
      setErro('Não foi possível carregar os títulos.');
      void fecharAbertura();
    });
    const sondar = async () => {
      clearTimeout(espera);
      const estado = await sondarServidor(sessao);
      if (!vivo) return;
      anotar('abertura.sonda', { estado, tentativa });
      if (estado === 'ok') { setAviso(null); avisoAbertura(null); void carregar(); return; }
      if (estado === 'recusado') { expirou(sessao); return; }
      await esperarNome();
      if (!vivo) return;
      setAviso(estado); avisoAbertura(estado);
      if (estado === 'offline') espera = setTimeout(() => { void sondar(); }, esperaNovaTentativa(++tentativa));
    };
    // a rede voltou: tenta na hora, sem esperar a próxima volta
    const voltouRede = () => { if (vivo && espera !== undefined) void sondar(); };
    if (aberturaAtiva()) { window.addEventListener('online', voltouRede); void sondar(); } else void carregar();
    return () => {
      vivo = false; clearTimeout(hub.current); clearTimeout(tv.current); clearTimeout(espera);
      window.removeEventListener('online', voltouRede);
    };
  }, [sessao, recarga]);

  // cartão escolhido com o app já aberto: a pilha recomeça e abre o título por cima do Início
  useEffect(() => {
    const aoControle = () => {
      const a = cartaoEscolhido();
      if (!a) return;
      if (!sessaoViva.current) { alvoHub.current = a; return; }  // abre depois do login
      limpar();
      if (dadosVivos.current) abrirAlvo(a); else alvoHub.current = a;
    };
    window.addEventListener('appcontrol', aoControle);
    return () => window.removeEventListener('appcontrol', aoControle);
  }, []);

  // saiu do player: o Continuar mudou, o Smart Hub recebe os cartões de novo (o serviço ignora se nada mudou)
  const tinhaPlayer = useRef(false);
  useEffect(() => {
    const tem = pilha.some(r => r.tela === 'player');
    if (tinhaPlayer.current && !tem && sessao) {
      clearTimeout(hub.current);
      const s = sessao;
      hub.current = setTimeout(() => { void publicarSmartHub(s); }, 3000);
    }
    tinhaPlayer.current = tem;
  }, [pilha]);

  // a sessão guardada de antes da etapa 2 também vira perfil desta TV
  useEffect(() => { if (sessao) lembrarPerfil(sessao); }, []);

  /** Entrada, troca de perfil ou "Outro perfil": vira a sessão em uso e um perfil desta TV; a pilha recomeça. */
  function entrou(s: Sessao) { usarPerfil(s); limpar(); setSessao(s); }

  function sairDaConta() {
    if (sessao) sair(sessao);
    limpar(); setSessao(null); setDados(null); setAviso(null); avisoAbertura(null); limparSmartHub();
  }

  if (!sessao) return <Entrada aoEntrar={entrou} />;
  return (
    <>
      {dados && !dados.some(f => f.itens.length) ? <EstadoTela oculto={pilha.length > 0} texto="Nenhum título disponível. Escolha outro servidor." acoes={[{ nome: 'Trocar de servidor', fazer: () => abrir({ tela: 'servidores' }) }]} /> : dados
        ? <Inicio sessao={sessao} fileiras={dados} oculto={pilha.length > 0}
          semImagens={pilha.length > 0} aoAbrir={abrir} />
        : erro ? <EstadoTela oculto={pilha.length > 0} texto={erro} acoes={[
          { nome: 'Tentar de novo', fazer: () => setRecarga(n => n + 1) },
          { nome: 'Trocar de servidor', fazer: () => abrir({ tela: 'servidores' }) },
        ]} /> : <Esqueleto />}

      {pilha.map((r, i) => {
        const oculto = i < pilha.length - 1;
        if (r.tela === 'player') return <Player key={r.n} sessao={sessao} id={r.chave} inicio={r.inicio} aoVivo={r.aoVivo} aoSair={fechar}
          aoProximo={(id) => abrir({ tela: 'player', chave: id })} />;
        if (r.tela === 'medidas') return <Medidas key={r.n} aoSair={fechar} />;
        if (r.tela === 'titulo') {
          return <Titulo key={r.n} oculto={oculto} semImagens={pilha.some(r => r.tela === 'player')} aoFechar={fechar} sessao={sessao} chave={r.chave} nome={r.nome}
            aoServidores={() => abrir({ tela: 'servidores' })} aoTitulo={i => abrir({ tela: 'titulo', chave: i.Id, nome: i.Name, tipo: i.Type })}
            aoTocar={(id, inicio) => abrir({ tela: 'player', chave: id, inicio })} />;
        }
        if (r.tela === 'biblioteca') return <Biblioteca key={r.n} oculto={oculto} semImagens={pilha.some(r => r.tela === 'player')} aoFechar={fechar} sessao={sessao} chave={r.chave} aoAbrir={abrir} aoServidores={() => abrir({ tela: 'servidores' })} />;
        if (r.tela === 'servidores') return <Servidores key={r.n} oculto={oculto} aoFechar={fechar} sessao={sessao} aoTrocar={entrou} />;
        if (r.tela === 'perfis') return <Perfis key={r.n} oculto={oculto} aoFechar={fechar} sessao={sessao} aoTrocar={entrou} />;
        if (r.tela === 'canais') return <Canais aoServidores={() => abrir({ tela: 'servidores' })} key={r.n} oculto={oculto} aoFechar={fechar} sessao={sessao} aoTocar={(canal, lista) => abrir({ tela: 'player', chave: canal.Id, aoVivo: { canal, lista } })} />;
        if (r.tela === 'busca') return <Busca aoServidores={() => abrir({ tela: 'servidores' })} key={r.n} oculto={oculto} aoFechar={fechar} sessao={sessao} descoberta={dados?.find(f => f.itens.length > 0 && !/continuar|pr[oó]xim/i.test(f.titulo))} aoAbrir={abrir} />;
        return <Ajustes key={r.n} oculto={oculto} aoFechar={fechar} aoAbrir={abrir} aoSairDaConta={sairDaConta} />;
      })}
      {aviso && <AberturaAviso tipo={aviso} aoEntrarDeNovo={sairDaConta}
        aoTentar={() => { setAviso(null); avisoAbertura(null); setRecarga(n => n + 1); }} />}
      <RoteiroQuadro />
    </>
  );
}
