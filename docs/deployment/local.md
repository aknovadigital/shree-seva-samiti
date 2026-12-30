# On your own computer and Wi-Fi
Follow the README first. If something does not work:

| Problem | What to do |
|---|---|
| The black window closes at once | Install Node.js 22 LTS and restart the computer |
| "Port 8787 is in use" | Another START window is open. Close it |
| Phone shows "No connection to the server" | Same Wi-Fi? Not a guest network? Is the address typed exactly as in the black window, with `http://` and `:8787`? |
| Still no connection | Windows Security, Firewall, Allow an app, tick **Node.js** for *Private*. Then open the same address in the phone's browser; the admin login page must appear |
| The address changed | Wi-Fi routers can give a new address after a restart. Read the new one in the black window |
| Emulator instead of a phone | Use `http://10.0.2.2:8787` |

Data is kept in the folder `.data`. **RESET DEMO DATA.bat** brings back the first data, which is an empty database unless you chose a sample set.
