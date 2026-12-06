import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_app/my_app/login/login_share.dart';
import 'package:flutter_app/my_app/mine/crash_test_page.dart';
import 'package:flutter_app/my_app/mine/model/mine_model.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Debug 包默认展示；Release 包需要显式传
/// `--dart-define=ENABLE_CRASH_TEST=true` 才会出现。
const bool _enableCrashTestInRelease = bool.fromEnvironment('ENABLE_CRASH_TEST');

class SettingScreen extends StatelessWidget {
  final List<SettingModel> settingList = SettingModel.settingList;
  @override
  Widget build(BuildContext context) {
    final bool showCrashTest = kDebugMode || _enableCrashTestInRelease;
    return Scaffold(
      appBar: AppBar(
        title: Text("设置"),
        backgroundColor: Color(0xFF4B77B0),
      ),
      body: Container(
        color: Color(0xFFF6F6F6),
        child: ListView.builder(
          itemCount: settingList.length + (showCrashTest ? 1 : 0),
          itemBuilder: (BuildContext context, int index) {
            if (showCrashTest && index == settingList.length) {
              return cellCrashTest(context);
            }
            SettingCellType type = settingList[index].type;
            if (type == SettingCellType.empty) {
              return SizedBox(
                height: 10,
              );
            } else if (type == SettingCellType.loginOut) {
              return cellLoginOut(index, context);
            } else if (type == SettingCellType.checkVersion) {
              return cellCheckVersion(index);
            }
            return cell(index);
          },
        ),
      ),
    );
  }

  Widget cellCrashTest(BuildContext context) {
    return Container(
      margin: EdgeInsets.only(top: 10),
      color: Colors.white,
      child: ListTile(
        title: Text(
          "开发者测试（Crash 上报）",
          style: TextStyle(fontSize: 16),
        ),
        subtitle: Text(
          "Crashlytics / Sentry 测试入口",
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
        trailing: Icon(Icons.keyboard_arrow_right_sharp),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const CrashTestPage()),
          );
        },
      ),
    );
  }

  Widget cell(int index) {
    return Container(
      color: Colors.white,
      padding: EdgeInsets.only(top: 10, bottom: 10, left: 10, right: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            settingList[index].title,
            style: TextStyle(fontSize: 16),
          ),
          Icon(Icons.keyboard_arrow_right_sharp)
        ],
      ),
    );
  }

  Widget cellCheckVersion(int index) {
    return Container(
      color: Colors.white,
      padding: EdgeInsets.only(top: 10, bottom: 10, left: 10, right: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            settingList[index].title,
            style: TextStyle(fontSize: 16),
          ),
          Row(
            children: [
              Text(
                "1.5.0",
                style: TextStyle(fontSize: 16, color: Colors.grey),
              ),
              Icon(Icons.keyboard_arrow_right_sharp)
            ],
          )
        ],
      ),
    );
  }

  Widget cellLoginOut(int index, BuildContext context) {
    return InkWell(
      onTap: () {
        loginOut().then((a) {
          LoginShare share = LoginShare.getInstance();
          share.logoutCallBack();
          Navigator.pop(context);
          Fluttertoast.showToast(msg: "退出登录成功", gravity: ToastGravity.CENTER);
        });
      },
      child: Container(
        color: Colors.white,
        padding: EdgeInsets.only(top: 10, bottom: 10, left: 10, right: 10),
        child: Text(
          settingList[index].title,
          style: TextStyle(fontSize: 16, color: Colors.red),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Future<void> loginOut() async {
    SharedPreferences perferences = await SharedPreferences.getInstance();
    perferences.remove("token");
    perferences.remove("phoneNumber");
  }
}
