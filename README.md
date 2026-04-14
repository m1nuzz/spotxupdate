# spotxupdate

```
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12; $p='-new_theme -confirm_spoti_recomended_over -podcasts_off -block_update_on -start_spoti'; iex "& { $(try { iwr -useb 'https://raw.githubusercontent.com/SpotX-Official/spotx-official.github.io/main/run.ps1' } catch { $p+=' -m'; iwr -useb 'https://spotx-official.github.io/run.ps1' }) } $p"
```
