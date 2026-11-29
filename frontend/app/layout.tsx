import './globals.css';
import type { Metadata } from 'next';

export const metadata: Metadata = {
  title: 'Pegasus Launchpad',
  description: 'Discover, create, trade and graduate the next great token.'
};

export default function RootLayout({children}:{children:React.ReactNode}){
  return <html lang="en"><body>{children}</body></html>;
}
