[MLO] Up-n-Atom Burger Vinewood [Add-On SP / FiveM]  ver 1.1 (for GTA V Legacy)

(coordinates: X = 80.76  Y = 273.01  Z = 110.21)


Fully built interior for the store on Vinewood, with restrooms, and a back room & office area.

Also included is an updated scenario for the area that makes a few peds spawn inside of the store.


updates for version 1.1:

* corrected the position of the lights along the top side of the building
* removed the collision bits for the missing canopy on the drive-thru side
* also removed the drive-thru side canopy from the hw1_01_slod1_children file, as well as the lod for the non-existant order box
* added a light for the booth, and some smoke effects for the burgers on the grill, and added a waste basket to each restroom
* some other small miscellaneous tweaks/fixes

Also removed the x64\levels\gta5\scenario folder from the dlc, which was causing the scenario file items to be duplicated in the game (the file must now be 
manually copied to the mods\update\update.rpf\x64\levels\gta5\scenario location)


Installation
------------

For Single Player:

Copy the vw_upna folder into "mods\update\x64\dlcpacks"

Then add the following line to the bottom of the dlclist.xml file (located at "mods\update\update.rpf\common\data"):

<Item>dlcpacks:/vw_upna/</Item>


For FiveM: Add the vw_upna folder to the resource folder, then add "ensure vw_upna" to the server.cfg


For the updated scenario - copy the vinewood.ymt file located in the \scenarioadd folder of the archive to the following location: 

 GTAV\mods\update\update.rpf\x64\levels\gta5\scenario

Make sure to back up the previous version of the file (if it exists at the above location) first.

If using my Vinewood Boulevard 24/7 MLO as well - you can copy the vinewood.ymt file located in the \scenarioadd\vwb247adds folder which includes the scenarios 
for both MLOs.


Also, in the \altconset folder of the achive there is an alternate set of content.xml and setup2.xml files to try if there are any issues loading the mlo.


Notes
-----

For those using my Vinewood Boulevard 24/7 MLO - you can copy the hi@hw1_01_0.ybn and hw1_01_0.ybn files located in the \add4vwb247 folder of this archive to the 
following location for the vw_upna MLO:

 mods\update\x64\dlcpacks\vw_upna\dlc.rpf\x64\levels\gta5\vw_upna_pd27col.rpf


For those using the Map Fixes mod - you can copy the hw1_01_0.ybn file located in the \add4MapFixes folder of this archive (or the one from the \add4vwb247 folder 
if using both the vwb_247 and vw_upna mlos) to the following location:

 mods\update\x64\dlcpacks\spmapfixes\dlc.rpf\x64\levels\gta5\_citye\hollywood_01\hw1_01.rpf

Make sure to back up the previous version of the file first.


For those using the NaturalVision Evolved visual graphics mod - you can copy the hw1_01_b.ydr file located in the \add4NVE folder of this archive to the following 
location:

 mods\update\x64\dlcpacks\NVE_3\dlc.rpf\x64\hw.rpf

Make sure to back up the previous version of the file first.

_____

