// CommonJS fallback startup file for older CloudLinux Passenger setups
'use strict';

import('./src/server.js').catch((err) => {
  console.error('[saic-campus] Failed to start server:', err);
  process.exit(1);
});
