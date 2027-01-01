// import 'dart:nativewrappers/_internal/vm/lib/typed_data_patch.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:dating/core/config.dart';
// import 'package:dating/core/ui.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/screens/splash_bording/onBordingProvider/onbording_provider.dart';
import 'package:dating/presentation/widgets/main_button.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/svg.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/ui.dart';
import '../../../language/localization/app_localization.dart';
import '../other/profileAbout/detailprovider.dart';
import '../other/profileAbout/detailscreen.dart';
import 'dart:ui' as ui;

final Set<Marker> _markers = {};
Future<Uint8List> getImages(String path, int width) async{
  ByteData data = await rootBundle.load(path);
  ui.Codec codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetHeight: width);
  ui.FrameInfo fi = await codec.getNextFrame();
  return(await fi.image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}
class MapScreen extends StatefulWidget {
  static const mapScreenRoute = "/mapScreen";
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  late HomeProvider homeProvider;
  int _selectedProfileIndex = 0;

  @override
  void dispose() {
    super.dispose();
    homeProvider.mapDataList.clear();
    homeProvider.markers.clear();
  }



  @override
  void initState() {
    super.initState();
    homeProvider = Provider.of<HomeProvider>(context, listen: false);
    if (!homeProvider.hasLocation) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      homeProvider.loadDataFrorMap(context).then((value) {
        if (!mounted) return;
        if (homeProvider.mapModelLoaded &&
            homeProvider.mapModel.profilelist?.isNotEmpty == true) {
          fun();
        }
        setState(() {});
      });
    });
  }


  fun(){
    if (kIsWeb || !homeProvider.mapModelLoaded) return;
    final profiles = homeProvider.mapModel.profilelist ?? const [];
    if (profiles.isEmpty) return;
    final first = profiles.first;
    final firstLat = double.tryParse((first.profileLat ?? '').toString());
    final firstLng = double.tryParse((first.profileLongs ?? '').toString());
    if (firstLat == null || firstLng == null) return;
    Future.delayed(
      const Duration(seconds: 1),
      () {
        if (!mounted) return;
        updateMarker(
          context: context,
          profileuimage: "assets/icons/Pin.png",
          id: first.profileId ?? '0',
          lat1: firstLat,
          long1: firstLng,
          title: first.profileName ?? '',
          subTitle: first.profileBio ?? '',
        );
      },
    );
  }


  bool ontapvarable = false;

  Future<void> _retryLocation() async {
    final onboardingProvider =
        Provider.of<OnBordingProvider>(context, listen: false);
    await onboardingProvider.requestLocationIfAvailable();
    if (!mounted) return;

    final lat = onboardingProvider.lat;
    final long = onboardingProvider.long;
    if (lat == null || long == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Location is still unavailable.")),
      );
      return;
    }

    homeProvider.lat = lat;
    homeProvider.long = long;
    await homeProvider.loadDataFrorMap(context);
    if (!mounted) return;
    if (homeProvider.mapModelLoaded &&
        homeProvider.mapModel.profilelist?.isNotEmpty == true) {
      fun();
    }
    setState(() {});
  }


  Widget _buildWebNearbyMap(
    BuildContext context,
    List<dynamic> mapProfiles,
    double safeRadius,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF11131D) : const Color(0xFFF3F5FA);
    final gridColor = isDark
        ? Colors.white.withOpacity(0.05)
        : Colors.black.withOpacity(0.05);
    final ringColor = AppColors.appColor.withOpacity(isDark ? 0.24 : 0.18);
    final myLat = homeProvider.lat ?? 0.0;
    final myLng = homeProvider.long ?? 0.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final centerX = w / 2;
        final centerY = (h / 2) + 12;
        final maxOrbit = (math.min(w, h) * 0.34).clamp(72.0, 155.0);

        final pinWidgets = <Widget>[];
        for (int i = 0; i < mapProfiles.length; i++) {
          final p = mapProfiles[i];
          final pLat = double.tryParse((p.profileLat ?? '').toString());
          final pLng = double.tryParse((p.profileLongs ?? '').toString());
          double angle;
          double distRatio;
          if (pLat != null &&
              pLng != null &&
              (pLat != myLat || pLng != myLng)) {
            final dLat = pLat - myLat;
            final dLng = pLng - myLng;
            angle = math.atan2(-dLat, dLng);
            // Approx km distance (1 deg ~ 111 km)
            final approxKm = math.sqrt(dLat * dLat + dLng * dLng) * 111.0;
            distRatio = (approxKm / safeRadius).clamp(0.28, 0.96);
          } else {
            angle = (2 * math.pi * i) / math.max(mapProfiles.length, 1) - (math.pi / 4);
            distRatio = 0.45 + ((i % 3) * 0.18);
          }
          // Slight angular nudge so closely-located users don't stack on top of each other
          final spreadAngle = angle + (i * 0.14);
          final px = (centerX + math.cos(spreadAngle) * maxOrbit * distRatio)
              .clamp(34.0, w - 34.0);
          final py = (centerY + math.sin(spreadAngle) * maxOrbit * distRatio)
              .clamp(125.0, h - 145.0);

          final imgs = (p.profileImages as List?) ?? const [];
          final firstImg = imgs.isNotEmpty ? imgs.first.toString() : '';
          final isSelected = i == _selectedProfileIndex;
          final avatarSize = isSelected ? 48.0 : 38.0;

          pinWidgets.add(
            Positioned(
              left: px - (avatarSize / 2) - 4,
              top: py - (avatarSize / 2) - 4,
              child: GestureDetector(
                onTap: () {
                  setState(() => _selectedProfileIndex = i);
                  if (homeProvider.pageController.hasClients) {
                    homeProvider.pageController.animateToPage(
                      i,
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                    );
                  }
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected
                            ? AppColors.appColor
                            : Theme.of(context).cardColor,
                        boxShadow: [
                          BoxShadow(
                            color: (isSelected
                                    ? AppColors.appColor
                                    : Colors.black)
                                .withOpacity(isSelected ? 0.45 : 0.22),
                            blurRadius: isSelected ? 12 : 6,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: CircleAvatar(
                        radius: avatarSize / 2,
                        backgroundColor: Colors.grey.shade300,
                        backgroundImage: firstImg.isNotEmpty
                            ? ResizeImage(
                                NetworkImage("${Config.baseUrl}$firstImg"),
                                width: 120,
                              )
                            : null,
                        onBackgroundImageError:
                            firstImg.isNotEmpty ? (_, __) {} : null,
                        child: firstImg.isEmpty
                            ? Icon(Icons.person,
                                size: avatarSize * 0.5, color: Colors.grey)
                            : null,
                      ),
                    ),
                    if (isSelected)
                      Container(
                        margin: const EdgeInsets.only(top: 3),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.appColor,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          (p.profileName ?? '').toString().split(' ').first,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        }

        return Container(
          color: bgColor,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _NearbyRadarPainter(
                    center: Offset(centerX, centerY),
                    maxRadius: maxOrbit,
                    gridColor: gridColor,
                    ringColor: ringColor,
                  ),
                ),
              ),
              // Center "You" pin
              Positioned(
                left: centerX - 18,
                top: centerY - 18,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.appColor.withOpacity(0.18),
                    border: Border.all(color: AppColors.appColor, width: 2),
                  ),
                  child: Center(
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.appColor,
                      ),
                    ),
                  ),
                ),
              ),
              ...pinWidgets,
              if (mapProfiles.isEmpty)
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 110,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      "No profiles found within ${safeRadius.toStringAsFixed(0)} km. Tap Edit above to expand your radius.",
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    homeProvider = Provider.of<HomeProvider>(context);
    if (!homeProvider.hasLocation) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.location_off_rounded,
                    size: 52,
                    color: AppColors.appColor,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    "Location is unavailable. Enable location access to use map search.",
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: 220,
                    child: MainButton(
                      bgColor: AppColors.appColor,
                      title: "Retry location",
                      onTap: _retryLocation,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (homeProvider.isLoading) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          child: Center(child: CircularProgressIndicator(color: AppColors.appColor)),
        ),
      );
    }
    if (!homeProvider.mapModelLoaded) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: const SafeArea(
          child: Center(
            child: Text(
              "Map profiles could not be loaded. Please try again.",
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final mapProfiles = homeProvider.mapModel.profilelist ?? const [];
    final safeRadius = homeProvider.radius.clamp(10.0, 500.0);
    final firstLat = mapProfiles.isNotEmpty
        ? double.tryParse((mapProfiles[0].profileLat ?? '').toString())
        : null;
    final firstLng = mapProfiles.isNotEmpty
        ? double.tryParse((mapProfiles[0].profileLongs ?? '').toString())
        : null;
    final hasValidFirstCoords = firstLat != null && firstLng != null;
    return Scaffold(
      body: SafeArea(
        child: Stack(
                children: [

                  if (kIsWeb)
                    SizedBox.expand(
                      child: _buildWebNearbyMap(context, mapProfiles, safeRadius),
                    )
                  else ...[
                    ListView(
                      children: [
                        for (int a = 0; a < homeProvider.mapDataList.length; a++)
                          Transform.translate(
                            offset: Offset(-MediaQuery.of(context).size.width * 2, -MediaQuery.of(context).size.height * 2),
                            child: RepaintBoundary(
                              key  : homeProvider.mapDataList[a]["gkey"],
                              child: homeProvider.mapDataList[a]["widget"],
                            ),
                          )
                      ],
                    ),

                    !hasValidFirstCoords ?
                    GoogleMap(
                      zoomControlsEnabled: false,
                      mapType: MapType.normal,
                      initialCameraPosition: homeProvider.kGooglePlex,
                    )
                        :  GoogleMap(
                      onMapCreated: (GoogleMapController controller) {
                        if (!mounted) return;
                        setState(() {
                          homeProvider.updateMapController(controller);
                        });
                      },
                      mapType: MapType.normal,
                      padding: const EdgeInsets.only(top: 110),
                      myLocationEnabled: true,
                      zoomGesturesEnabled: true,
                      tiltGesturesEnabled: true,
                      zoomControlsEnabled: false,
                      initialCameraPosition: CameraPosition(
                        target: LatLng(firstLat, firstLng),
                        zoom: 12,
                      ),
                      markers: _markers,
                    ),
                  ],


                  Row(
                    children: [

                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.all(20),
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            color: Theme.of(context).cardColor,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [

                                        Row(
                                          children: [

                                            SvgPicture.asset(
                                              "assets/icons/Location.svg",
                                              colorFilter: ColorFilter.mode(AppColors.appColor, BlendMode.srcIn),
                                              height: 22,
                                              width: 22,
                                            ),

                                            const SizedBox(
                                              width: 6,
                                            ),

                                            Flexible(
                                              child: RichText(
                                                  overflow: TextOverflow.ellipsis,
                                                  maxLines: 1,
                                                  text: TextSpan(children: [
                                                TextSpan(text: AppLocalizations.of(context)?.translate("Location (Within ") ?? "Location (Within ",style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall!
                                                    ),
                                                TextSpan(
                                                    text: safeRadius.toStringAsFixed(2),style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall!
                                                    ),
                                                TextSpan(text: AppLocalizations.of(context)?.translate(" km)") ?? " km)",style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall!
                                                    ),
                                              ])),
                                            ),
                                          ],
                                        ),

                                        Row(
                                          children: [

                                            const SizedBox(
                                              width: 8,
                                            ),

                                            homeProvider.location.isEmpty ?  Text("Your Current Location",style: Theme.of(context).textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w800),maxLines: 1,overflow: TextOverflow.ellipsis,) :
                                            Expanded(
                                              child: SizedBox(
                                                child: Text(
                                                  homeProvider.location,
                                                  style: Theme.of(context).textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w800),maxLines: 1,overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ),

                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  homeProvider.isedit
                                      ? InkWell(
                                          onTap: () {
                                            homeProvider.updateisEdit();
                                          },
                                          child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                              decoration: BoxDecoration(
                                                borderRadius: BorderRadius.circular(24),
                                                color: AppColors.appColor,
                                              ),
                                              child: Row(
                                                children: [

                                                  SvgPicture.asset(
                                                      "assets/icons/edit.svg",
                                                      height: 18,
                                                      width: 18,
                                                      colorFilter: ColorFilter.mode(
                                                              AppColors.white,
                                                              BlendMode.srcIn
                                                      )),

                                                  const SizedBox(
                                                    width: 6,
                                                  ),

                                                  Text(
                                                    AppLocalizations.of(context)?.translate("Edit") ?? "Edit",
                                                    style: Theme.of(context).textTheme.bodySmall!.copyWith(color: AppColors.white),
                                                    overflow: TextOverflow.ellipsis,
                                                    maxLines: 1,
                                                  ),

                                                ],
                                              )),
                                        )
                                      : const SizedBox(),
                                ],
                              ),
                              homeProvider.isedit ? const SizedBox() : const SizedBox(height: 12),
                              homeProvider.isedit
                                  ? const SizedBox()
                                  : SliderTheme(
                                      data: SliderThemeData(overlayShape: SliderComponentShape.noOverlay),
                                      child: Slider(
                                        value: safeRadius,
                                        max: 500,
                                        min: 10,
                                        activeColor: AppColors.appColor,
                                        inactiveColor: AppColors.greyLight,
                                        label: safeRadius.abs().toString(),
                                        onChanged: (double value) async {
                                          homeProvider.updateRadius(value);
                                        },
                                      ),
                                    ),
                              homeProvider.isedit
                                  ? const SizedBox()
                                  : const SizedBox(height: 12),
                              homeProvider.isedit
                                  ? const SizedBox()
                                  : MainButton(bgColor: AppColors.appColor,
                                      title: AppLocalizations.of(context)?.translate("Continue") ?? "Continue",
                                      onTap: () async {

                                        SharedPreferences prefs = await SharedPreferences.getInstance();
                                        prefs.setDouble("rediuse", homeProvider.radius);

                                        homeProvider.updateisEdit();

                                        homeProvider.mapDataList.removeWhere((element) {
                                          return element["id"] != "${Provider.of<HomeProvider>(context, listen: false).uid}";
                                        });

                                        homeProvider.markers.removeWhere((marker) {
                                          return marker.markerId.value != "${Provider.of<HomeProvider>(context, listen: false).uid}";
                                        });

                                        double? redises = prefs.getDouble("rediuse");


                                        final currentUid = (homeProvider.uid ??
                                                homeProvider.userlocalDataOrNull?.userLogin?.id ??
                                                "")
                                            .toString();
                                        if (currentUid.isNotEmpty) {
                                          await homeProvider.mapData(
                                            uid: currentUid,
                                            lat: homeProvider.lat.toString(),
                                            long: homeProvider.long.toString(),
                                            radius: (redises ?? safeRadius).toString(),
                                          );
                                        }

                                        fun();

                                      }),
                            ],
                          ),
                        ),
                      )

                    ],
                  ),

                  mapProfiles.isEmpty ? const SizedBox() :   Positioned(

                    bottom: 84,
                    child: SizedBox(
                      height: 110,
                      width: MediaQuery.of(context).size.width,
                      child: Builder(builder: (context) {
                        return PageView.builder(
                          controller: homeProvider.pageController,
                          itemCount: mapProfiles.length,
                          scrollDirection: Axis.horizontal,
                          onPageChanged: (index) {
                            setState(() => _selectedProfileIndex = index);
                            if (kIsWeb) return;
                            final p = mapProfiles[index];
                            final pLat = double.tryParse((p.profileLat ?? '').toString());
                            final pLng = double.tryParse((p.profileLongs ?? '').toString());
                            if (pLat != null && pLng != null) {
                              updateMarker(
                                context: context,
                                profileuimage: "assets/icons/Pin.png",
                                id: p.profileId ?? '$index',
                                lat1: pLat,
                                long1: pLng,
                                title: p.profileName ?? '',
                                subTitle: p.profileBio ?? '',
                              );
                              Future.delayed(
                                const Duration(milliseconds: 100),
                                () {
                                  if (!mounted) return;
                                  homeProvider.updatePosition(
                                    pLat.toString(),
                                    pLng.toString(),
                                  );
                                  setState(() {});
                                },
                              );
                            }
                          },
                          itemBuilder: (context, index) {
                            final profile = mapProfiles[index];
                            final imgs = profile.profileImages ?? const [];
                            final firstImg = imgs.isNotEmpty ? imgs.first.toString() : '';

                            return InkWell(
                              onTap: () {
                                if(ontapvarable){
                                  return;
                                }else{
                                  ontapvarable = true;
                                }
                                var lat = Provider.of<OnBordingProvider>(context, listen: false).lat ?? homeProvider.lat;
                                var long = Provider.of<OnBordingProvider>(context, listen: false).long ?? homeProvider.long;
                                final viewerUid = (homeProvider.uid ??
                                        homeProvider.userlocalDataOrNull?.userLogin?.id ??
                                        "")
                                    .toString();

                                Provider.of<DetailProvider>(context, listen: false).updateIsMatch(true);
                                Provider.of<DetailProvider>(context, listen: false).status = "1";
                                Provider.of<DetailProvider>(context, listen: false).detailsApi(uid: viewerUid, lat: lat.toString(), long: long.toString(), profileId: profile.profileId ?? '').then((value) {
                                  if (!mounted) return;
                                  Navigator.pushNamed(
                                    context,
                                    DetailScreen.detailScreenRoute,
                                  );

                                  ontapvarable = false;
                                  setState(() {

                                  });

                                });

                              },
                              child: Container(
                                margin: const EdgeInsets.all(15),
                                decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: Theme.of(context).cardColor),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                height: 100,
                                width: 100,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    CircleAvatar(
                                      radius: 28,
                                      backgroundColor: Theme.of(context).dividerColor.withOpacity(0.2),
                                      backgroundImage: firstImg.isNotEmpty
                                          ? ResizeImage(
                                              NetworkImage("${Config.baseUrl}$firstImg"),
                                              width: 160,
                                            )
                                          : null,
                                      onBackgroundImageError: firstImg.isNotEmpty ? (_, __) {} : null,
                                      child: firstImg.isEmpty
                                          ? const Icon(Icons.person, color: Colors.grey)
                                          : null,
                                    ),
                                    const SizedBox(width: 10),

                                    Expanded(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [

                                          Text("${(profile.profileName ?? '').toString().trim()}, ${profile.profileAge ?? ''}", style: Theme.of(context).textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w800, overflow: TextOverflow.ellipsis,), maxLines: 1),

                                          const SizedBox(height: 2),

                                          Text((profile.profileBio ?? '').toString(), style: Theme.of(context).textTheme.bodySmall!, maxLines: 1, overflow: TextOverflow.ellipsis),

                                        ],
                                      ),
                                    ),
                                    Container(
                                      height: 45,
                                      width: 45,

                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: AppColors.appColor,
                                      ),

                                      child: Center(
                                          child: SvgPicture.asset('assets/icons/Heart-fill.svg', colorFilter: ColorFilter.mode(AppColors.white, BlendMode.srcIn))
                                      ),

                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      }),
                    ),
                  ),

                ],
         ),
      ),
    );
  }
}



class _NearbyRadarPainter extends CustomPainter {
  final Offset center;
  final double maxRadius;
  final Color gridColor;
  final Color ringColor;

  _NearbyRadarPainter({
    required this.center,
    required this.maxRadius,
    required this.gridColor,
    required this.ringColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    const step = 36.0;
    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final ringPaint = Paint()
      ..color = ringColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final fillPaint = Paint()
      ..color = ringColor.withOpacity(0.06)
      ..style = PaintingStyle.fill;

    for (final factor in [0.35, 0.68, 1.0]) {
      final r = maxRadius * factor;
      canvas.drawCircle(center, r, fillPaint);
      canvas.drawCircle(center, r, ringPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _NearbyRadarPainter oldDelegate) =>
      oldDelegate.center != center ||
      oldDelegate.maxRadius != maxRadius ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.ringColor != ringColor;
}

 Future updateMarker({id,lat1, long1,title,subTitle,profileuimage,context}) async {
  if (kIsWeb) return;
  final Uint8List markIcons = await getImages("$profileuimage", 100);
    _markers.clear(); // Clear previous marker
    _markers.add(
      Marker(
        markerId: MarkerId(id),
        position: LatLng(lat1, long1),
        onTap: (){
          showDialog(
            barrierColor: Colors.transparent,
            context: context,
            builder: (context) {
              return StatefulBuilder(builder: (context, setState) {
                return Dialog(
                  alignment: const Alignment(0,-0.22),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                  elevation: 0,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      color: Theme.of(context).cardColor,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontSize: 14,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          subTitle,
                          maxLines: 1,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.8),
                            fontSize: 14,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },);
            },
          );
        },
        icon: BitmapDescriptor.fromBytes(markIcons),
        draggable: true,
        onDragEnd: (newPosition) {
        },
      ),
    );
  // });
}