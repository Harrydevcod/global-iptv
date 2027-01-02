export function Spinner({ size = 40 }: { size?: number }) {
  return <div className="rounded-full animate-spin" style={{ width: size, height: size, border: '4px solid var(--c-white-15)', borderTopColor: 'var(--c-primary)' }} />;
}
