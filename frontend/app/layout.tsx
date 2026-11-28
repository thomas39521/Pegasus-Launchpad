import './globals.css';
import { AppShell } from '@/components/AppShell';

export const metadata = { title: 'Pegasus Launchpad', description: 'A beautiful token launchpad for the Pegasus ecosystem' };
export default function RootLayout({children}:{children:React.ReactNode}) { return <html lang="en"><body><AppShell>{children}</AppShell></body></html> }
