export function Spinner({ size = 40 }: { size?: number }) {
  return <div className="rounded-full animate-spin" style={{ width: size, height: size, border: '4px solid rgba(255,255,255,0.15)', borderTopColor: '#a77cff' }} />;
}
