// main.swift に置くと、main.swift を実行しないテストでは作られず、使ったところで落ちる
let akazaServerProcess = AkazaServerProcess()
let akazaClient = JSONRPCClient(serverProcess: akazaServerProcess)
