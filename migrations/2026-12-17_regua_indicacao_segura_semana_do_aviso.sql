-- Os pedidos de indicação da régua ficam fora da semana do aviso da conta de 2027.
--
-- O aviso aos clientes sobre a conta de 2027 (Fio B de 75% e ECR) sai em 04/01 e 06/01/2027, metade em cada dia.
-- Decisão do Vitor em 17/12: "pode seguir com as recomendações". Pedir indicação na mesma semana em que o
-- cliente lê que a conta sobe não combina, então os pedidos de indicação (d45_indica1 e d90_indica2) que
-- sairiam de 04/01 a 08/01 ficam para segunda, 11/01. Os pedidos da foto da conta seguem.
--
-- Entram também os marcados para 01/01 (feriado) e para 02/01 (sábado): a régua não roda nesses dias e os
-- mandaria na segunda, 04/01, o dia do aviso.
--
-- Simulado antes, em 17/12: 10 linhas, 7 que sairiam e 3 com o bloqueio "sem autorização para marketing"
-- (não sairiam de qualquer jeito). Todas com data_limite depois de 11/01 (de 26/01 a 01/02).
-- Rodar de novo não mexe nas mesmas linhas: depois da primeira vez elas ficam com adiado_para = 11/01.
update public.regua_contatos
   set adiado_para = date '2027-01-11'
 where status = 'pendente'
   and modelo in ('d45_indica1', 'd90_indica2')
   and coalesce(adiado_para, data_programada) between date '2027-01-01' and date '2027-01-08'
   and data_limite >= date '2027-01-11';
