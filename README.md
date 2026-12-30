# Bonfire.Translation

An extension for [Bonfire](https://bonfire.cafe/) that translates posts into the reader's language.

It works with two translation services:

- [LibreTranslate](https://libretranslate.com/), which is open source and which you can host yourself
- [DeepL](https://www.deepl.com/), which needs an API key

## Setting it up

Admins can set up a service for the whole instance, and members can use their own server or key instead. Both are in the settings, under translation. For LibreTranslate, enter the server's address, and an API key if it needs one. For DeepL, enter your API key.

The text of a post is sent to the service you choose, so pick one you trust. If the first service fails, the other one is tried. Translations are cached, so the same text isn't sent again each time someone reads it.

## Adding another service

Write a module that implements `Bonfire.Translation.Behaviour`. The LibreTranslate and DeepL adapters in `lib/adapters` are good examples.

## Copyright and License

Copyright (c) 2025 Bonfire Contributors

This program is free software: you can redistribute it and/or modify
it under the terms of the GNU Affero General Public License as
published by the Free Software Foundation, either version 3 of the
License, or (at your option) any later version.

This program is distributed in the hope that it will be useful, but
WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
Affero General Public License for more details.

You should have received a copy of the GNU Affero General Public
License along with this program.  If not, see <https://www.gnu.org/licenses/>.
