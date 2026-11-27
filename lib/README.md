# lib/

`pl2detlog.js` is [pl2detlog](https://github.com/luciangreen/pl2detlog) (BSD-3-Clause), as
lucianos-web ships it in `web/lib/`. VetusiaCard uses LucianOS's own `/lib/pl2detlog.js` when the
page has one (LucianOS on the web), and this copy otherwise (LucianOS with its server, or the
app on its own). To update it:

    cp ../lucianos-web/web/lib/pl2detlog.js lib/
