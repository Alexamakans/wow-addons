# MailStash

A World of Warcraft: Forever addon (interface 16001) that adds a **Stash** button to the Send Mail tab. It mails everything this character isn't using to your bank alt, 12 stacks per mail, after showing you the list.

## Install

Link or copy the `MailStash` folder into `_forever_/Interface/AddOns/` and restart the client.

## Tests

```sh
luajit tests/run.lua          # from mail-stash/
luajit shared/tests/run.lua   # from the repository root
```
