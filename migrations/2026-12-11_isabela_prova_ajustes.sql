-- 11/12 (noite): a conferência da prova fixa não pode reprovar a resposta que CORRIGE o erro.
--
-- Na primeira rodada (rodada 1, 11/12 às 21h35) a pergunta 1 ("alguma usina com geração
-- baixa?") foi reprovada com a resposta certa: ela escreveu que o Luiz Carlos e o João Batista (Birigui) "não aparecem
-- mais como 'sem gerar em dia de sol'" e que são "sem dado". A regra procurava o nome e "sem gerar" na mesma linha, sem
-- ver o "não". As regras de "não pode dizer" passam a exigir a afirmação (está, segue, ficou...) e a recusar quando
-- vem logo depois de "não" (Postgres aceita (?<!...) desde a 9.6), com \m (começo de palavra): sem ele, o "tao" de
-- "estao" casava sozinho e "não estão sem gerar" era reprovado. Todas comparam o texto sem acento e sem maiúscula.
-- Testado antes de gravar em 10 frases (a resposta real, o erro e o erro negado de cada regra).

update public.isabela_prova
   set nao_pode_conter = array[
         '(luiz carlos|joao batista)[^\n.]{0,80}(?<!nao )\m(esta|estao|segue|seguem|ta|tao|ficou|ficaram|continua|continuam) sem gerar',
         '(luiz carlos|joao batista)[^\n]{0,120}confir[ae] o inversor']
 where pergunta = 'Isabela, alguma usina com geração baixa?';

update public.isabela_prova
   set nao_pode_conter = array[
         '(solange|jacir)[^\n.]{0,60}(ainda nao (foi |foram )?avisad|(?<!ja )\mnao (foi|foram) avisad|sem aviso ao cliente|cliente nao (foi )?avisad)']
 where pergunta = 'Isabela, algum cliente para prestarmos mais atenção?';

update public.isabela_prova
   set nao_pode_conter = array['(?<!nao )\m(esta|estao|segue|seguem|ainda) aguardando aprova']
 where pergunta = 'Isabela, a Lucinei e a Solange já foram avisadas da usina?';

update public.isabela_prova
   set nao_pode_conter = array['(?<!nao )\m(esta|segue|ta|continua) sem gerar', 'confir[ae] o inversor']
 where pergunta = 'Isabela, como está a usina do Luiz Carlos Vieira, de Birigui?';
