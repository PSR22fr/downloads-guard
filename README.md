# Downloads Guard

Scans everything that enters your Windows Downloads folder with Microsoft Defender, and tells you the result.

Defender already checks new files, but silently. Downloads Guard adds a clear answer for each file, plus warnings Defender doesn't give:

- **Disguised files** such as `invoice.pdf.exe`
- **Password-protected zip, rar and 7z files**, whose contents no scanner can see
- **Archives that can't be read**

It never opens or runs a file. A small window shows recent files and lets you scan the whole folder or turn the guard off.

## Install

You need Windows 10 or 11 with Microsoft Defender on. [7-Zip](https://www.7-zip.org/) in its usual folder is needed for the rar and 7z password check. Without it, those files are reported as unreadable.

1. Download this repo and put it in a folder you'll keep.
2. In that folder, run:

   ```
   powershell -ExecutionPolicy Bypass -File setup.ps1
   ```

3. Open **Downloads Guard** from the Start menu.

Files already in Downloads are noted, not rescanned. Use **Scan all of Downloads** for those.

To remove it, run the same command with `-Remove` at the end.

## Privacy

Downloads Guard makes no network connections. Its log stays in `%LOCALAPPDATA%\DownloadsGuard`. Defender has its own sharing settings in Windows Security.

## Limits

"No threats found" means nothing known was found. New malware can be missed.

## License

MIT
