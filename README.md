# Chatist (Flutter + Firebase, free)

Package name: alam.chat.in

Login: username + password (free). Photo/DP text (base64) ban ke Firestore mein jaati hai. Home mein Recent/Saved/Favourite tabs, search, settings, group, pin/lock/block.

## Setup (ek baar)
1. Firebase: project banao, Android app add karo (package `alam.chat.in`), `google-services.json` download karo
2. Authentication -> Sign-in method -> Email/Password ON
3. Firestore Database banao, Rules mein `firestore.rules` ka text paste karke Publish karo (har update ke baad dobara paste karna)
4. `google-services.json` ko repo ke root mein daalo (build isse firebase_options.dart khud banata hai)
5. Actions -> Create Keystore chalao, SHA1 aur SHA256 Firebase mein fingerprint ke roop mein daalo
6. Actions -> Build APK chalao -> Artifact chat-app-apk download karke install karo
