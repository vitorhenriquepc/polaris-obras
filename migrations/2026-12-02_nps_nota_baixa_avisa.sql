-- 2026-12-02 — Nota baixa pelo formulário avisa a pós-venda
--
-- Por quê: a DOLORES DOS SANTOS MEIRA (4914) respondeu a pesquisa pelo formulário
-- (nps.html → salvar_nps) em 24/11 com nota 8 e uma reclamação de venda (esperava
-- energia no apagão sem bateria, a instalação demorou, a carência do pagamento não
-- veio). Ninguém da equipe soube: o formulário grava a nota e não avisa ninguém. Pelo
-- WhatsApp havia um aviso, mas ele também nunca chegou (o nps-resposta chamava o
-- notificar-grupo com os campos errados; corrigido na v4 do nps-resposta, 02/12).
--
-- O que faz: quando o formulário grava uma nota abaixo de 9 (origem 'cliente'), o
-- gatilho chama o nps-resposta com {avisar_nps: obra}, que manda à pós-venda
-- (equipe.resp_posvenda), no privado, a nota e o comentário. Nada vai ao cliente.
-- A chamada sai pelo pg_net, depois do commit: se a gravação falhar, nada é enviado,
-- e uma falha do aviso nunca derruba a resposta do cliente (exception abaixo).
--
-- Só avisa de novo quando a nota ou o comentário mudam (o formulário regrava a linha
-- se o cliente responder outra vez). A DOLORES não é avisada por esta migração: a
-- nota dela é de antes, e fica para o Vitor decidir (CLAUDE.md §10).

create or replace function public.nps_avisa_nota_baixa()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if tg_op = 'UPDATE' and old.nota is not distinct from new.nota
     and old.comentario is not distinct from new.comentario then
    return null;
  end if;
  begin
    perform net.http_post(
      url := 'https://dakubhcgohiwzyqiegqf.supabase.co/functions/v1/nps-resposta',
      headers := jsonb_build_object('Content-Type', 'application/json'),
      body := jsonb_build_object('token', (select valor from config where chave = 'cron_token'),
                                 'avisar_nps', new.obra_id),
      timeout_milliseconds := 30000);
  exception when others then
    raise warning 'nps_avisa_nota_baixa: aviso não saiu (%)', sqlerrm;
  end;
  return null;
end;
$function$;

revoke execute on function public.nps_avisa_nota_baixa() from public;
revoke execute on function public.nps_avisa_nota_baixa() from anon;
revoke execute on function public.nps_avisa_nota_baixa() from authenticated;

create or replace trigger trg_nps_nota_baixa
after insert or update of nota, comentario on public.nps
for each row
when (new.nota < 9 and new.origem = 'cliente')
execute function public.nps_avisa_nota_baixa();
