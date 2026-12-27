# Thicket
Media Delivery Platform based on IPFS,OpenSeed,and HIVE

Written completely in Godot, Thicket is a one stop shop for Games,and Music. Thicket's goal is to create a complete solution for indie game devs and independant musicians. Thicket uses OpenSeed which is currently being developed in concert with Thicket and various other social platforms in order to create Open Source network for communications, online storage, and digital asset ownership. Check out OpenSeed's github repo [here](https://github.com/OpenSeedINC/OpenSeed/)

# Desktop and arcade (0.4.5)

Thicket is one app with two faces, and asks which it is at its first start:

- **Your own computer:** the 2020 desktop, working again on Thicket's servers instead of OpenSeed: the games store and your library, your groups, news and history, and a player for the music you already have. Settings has Thicket (music folder, this computer's apps, light or dark, start page), System (full screen, the arcades' benchmark, "Use this as an arcade machine"), Network (account, server, your companies with their locations and your rights) and, for company members and reviewers, Tools. Reviewers also get Games > Reviews: play a build that waits for review, write a report with pictures and videos, approve or reject it. Such builds are kept in `user://reviews`, apart from installed games, and go once they are decided.
- **An arcade machine:** the arcade's menu, linked to Thicket-Service on the same machine. Thicket-OS and arcades from before 0.4.5 are always this, without being asked. On other machines "This machine" has the way back to the desktop.

`Backend/app_mode.gd` decides; `start.tscn` asks. Tests, all with no network: `tests/start.sh` (which face opens), `tests/desktop.sh` (`TEST=desktop`, `desktop_account`, `desktop_games`, `desktop_music`, `desktop_pages`, `desktop_sizes` or `desktop_social`: checks and pictures of the desktop's pages), `tests/portrait.sh` and `tests/setup_relink.sh` (the arcade).

# Current version 

During development Thicket will stay in lockstep with the lastest beta version of Godot (3.2 beta 5 at time of writing). Once the project becomes stable and has all the features laid out in the MVP we will branch out and have a stable and development branch. Until that time breakage may happen. 

# Getting involved. 

As the project is under heavy development and not yet ready for community code involvement but feel free to create issues or join the conversation in discord, 

Discord chat: https://discord.gg/87HjXNX

# Game Developers

One of OpenSeed's core functions is to give Steamcloud like services for games (chat,save file syncing,leaderboards,etc.) that is cross platform (even cross game!). If you are currently working on a game using Godot feel free to drop in to the discord so we can fine tune the experience for you!


