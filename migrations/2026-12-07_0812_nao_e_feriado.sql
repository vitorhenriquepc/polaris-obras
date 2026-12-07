-- 08/12 não é feriado em Araçatuba (Vitor, 07/12: "amanhã não é feriado em araçatuba").
--
-- A tabela `feriados` tinha "Padroeira de Araçatuba" (municipal) em 08/12/2026 e 08/12/2027,
-- ativos, sem migração que os criasse. Com eles, o sistema trataria 08/12 como feriado:
--   * a escada da Isabela (minutos_uteis e isabela-atendimento) não contaria o dia, e o cliente
--     que escrevesse no grupo leria o aviso de que o atendimento é de segunda a sexta;
--   * proximo_dia_util e soma_dias_uteis pulariam o dia (resumo do mês e prazo da vistoria);
--   * o resumo do mês contaria o zero do dia como "desligada" nas usinas com desliga_dias_semana.
-- Conferido antes de mudar: nenhuma vistoria pedida desde 24/11 e nenhuma mensagem da régua com
-- data mexida por causa dele. O feriado municipal de Araçatuba é o aniversário da cidade (02/12,
-- nas listas do TJSP e da CETESB); ele não entra aqui, porque a equipe trabalhou em 02/12/2026.
--
-- Desativa, não apaga (regra 3.6). Rodado em 07/12 pelo execute_sql.

update public.feriados
   set ativo = false
 where to_char(data, 'MM-DD') = '12-08'
   and nome = 'Padroeira de Araçatuba'
   and ativo;

-- Conferência (comando separado):
--   select count(*) from feriados where to_char(data,'MM-DD') = '12-08' and ativo;  -- 0
--   select proximo_dia_util(date '2026-12-08');                                     -- 2026-12-08
