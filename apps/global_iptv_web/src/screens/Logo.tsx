export function Logo({ small = false }: { small?: boolean }) {
  return (
    <div className={`font-extrabold tracking-wide ${small ? 'text-3xl' : 'text-5xl'}`}>
      <span className="text-white">GLOBAL</span> <span className="text-accent">IPTV</span>
    </div>
  );
}
