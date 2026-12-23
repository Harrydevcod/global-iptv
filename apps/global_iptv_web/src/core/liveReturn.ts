// Ao sair do ecrã inteiro (Return ou OK duas vezes), a lista de canais volta
// com a pré-visualização do canal que estava a dar, para escolher outro.
export const liveReturn: { pending: boolean; id: string | null } = { pending: false, id: null };
