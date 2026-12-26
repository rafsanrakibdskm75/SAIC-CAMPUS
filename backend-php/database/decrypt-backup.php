<?php
declare(strict_types=1);

/**
 * Decrypt a backup created by Super Admin > Database Backup.
 *
 * Usage (on the server, where .env lives):
 *   php database/decrypt-backup.php storage/backups/backup-....sql.enc
 *
 * Writes the plain .sql next to it. The key is the dedicated
 * BACKUP_ENCRYPTION_KEY used by the server to encrypt it. Run this offline
 * on a trusted machine; never keep this script on a production server.
 */

require dirname(__DIR__) . '/src/bootstrap.php';

use SaicCampus\Core\Env;
use SaicCampus\Core\SecretBox;

$file = $argv[1] ?? '';
if ($file === '' || !is_file($file)) {
    fwrite(STDERR, "Usage: php database/decrypt-backup.php <backup.sql.enc>\n");
    exit(1);
}

$keyMaterial = Env::requireSecret('BACKUP_ENCRYPTION_KEY');
$plain = SecretBox::decrypt(trim((string) file_get_contents($file)), $keyMaterial);
if ($plain === '') {
    fwrite(STDERR, "Could not decrypt. Wrong key, or the file is damaged.\n");
    exit(1);
}

$out = preg_replace('/\.enc$/', '', $file) ?: ($file . '.sql');
file_put_contents($out, $plain);
@chmod($out, 0600);
echo "Wrote {$out} (" . strlen($plain) . " bytes)\n";
