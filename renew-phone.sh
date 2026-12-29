#!/bin/zsh
# Runs every hour in the background. Does nothing until the iPhone app has 3 days or less left, then reinstalls it over Wi-Fi.
# "./renew-phone.sh now" does it straight away.
here="${0:A:h}"; work="$HOME/Library/Caches/Complete Plan phone build"; mkdir -p "$work"
note="$work/expires.txt"; now=$(date +%s); until=$(cat "$note" 2>/dev/null || echo 0); left=$(( until - now ))
[[ $1 == now || $left -le 259200 ]] || exit 0
mkdir "$work/lock" 2>/dev/null || { [[ -n $(find "$work/lock" -maxdepth 0 -mmin +60) ]] || { echo "Already running."; exit 0; }; }
trap 'rmdir "$work/lock" 2>/dev/null' EXIT
# caffeinate only keeps the Mac from falling asleep halfway
if out=$(caffeinate -i "$here/install-phone.sh" --fresh 2>&1); then echo "$(date '+%F %T') $out"
else
  echo "$(date '+%F %T') $out"
  # Only speaks up when the app is about to stop opening, and at most once a day.
  if [[ $1 != now && $left -le 129600 && $(cat "$work/told.txt" 2>/dev/null) != $(date +%F) ]]; then
    date +%F > "$work/told.txt"
    osascript -e "display notification \"Unlock your iPhone on the same Wi-Fi as this Mac, or plug it in. The app stops opening on $(date -r $until '+%a %d %b, %H:%M').\" with title \"Complete Plan needs reinstalling on your iPhone\""
  fi
  exit 1
fi
