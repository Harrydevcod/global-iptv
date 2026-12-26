import { tr } from '../i18n';
import { useReceivedLabel } from './useReceived';

/** Linha por baixo do "A carregar…": mostra que os dados estão a chegar. */
export function ReceivedNote() {
  const label = useReceivedLabel((mb) => tr('{0} MB recebidos. Listas grandes podem demorar até um minuto.', mb));
  return label ? <div className="mt-2 text-[13px] text-[var(--c-dim)] tabular">{label}</div> : null;
}
