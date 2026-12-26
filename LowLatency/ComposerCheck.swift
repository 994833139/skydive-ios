// Synthetic input only. Does not connect to a device or send anything.
import Foundation

@main struct ComposerCheck {
    typealias Item = WeChatScreen.Item
    static func item(_ s:String, _ x:CGFloat, _ y:CGFloat, _ w:CGFloat, _ c:Float = 1) -> Item {
        Item(s,CGRect(x:x,y:y-0.01,width:w,height:0.02),confidence:c)
    }

    static func main() {
        let commands: [([String],VoiceDraftAction?)] = [
            (["确认发送。","确 认 发 送"],.message),
            (["确认评论！"],.comment), (["取消发送"],.cancel), (["取消评论"],.cancel),
            (["输入，晚上七点到"],.dictate("晚上七点到")),
            (["输入确认发送"],.dictate("确认发送")),
            (["输入验证码123456"],nil), (["确认发送吗"],nil), (["确认发送？"],nil),
            (["不确认发送"],nil), (["别确认评论"],nil), (["他说确认发送"],nil),
            (["确认发送","确认评论"],nil), (["确认发送","取消发送"],nil),
            (["发送这条"],nil), (["确认发送\n"],nil), ([""],nil), ([],nil)
        ]
        for (heard,expected) in commands {
            let result = WeChatFollowUpGrant(heard,began:100,voicedAt:101,now:102,composer:true)
            precondition(result?.voiceAction == expected && (expected == nil) == (result == nil))
        }
        let grant = WeChatFollowUpGrant(["确认评论"],began:100,voicedAt:101,now:102,composer:true)!
        precondition(grant.allows(after:98,now:103,lifetime:55))
        precondition(!grant.allows(after:100,now:103,lifetime:55))
        precondition(!grant.allows(after:40,now:103,lifetime:55))
        precondition(WeChatFollowUpGrant(["确认评论"],began:100,voicedAt:101,now:102) == nil)
        precondition(WeChatFollowUpGrant(["确认发送"],began:100,voicedAt:101,now:101.4,composer:true) == nil)

        let title = item("测试甲",0.435,0.087,0.13)
        let sheet = item("32 条评论",0.39,0.28,0.22)
        let key = item("SKY 1234",0.055,0.81,0.32)
        let empty = item("输入框为空",0.42,0.797,0.20)
        let draft = item("我的草稿",0.42,0.797,0.18)
        let pending = item("等待发送",0.42,0.797,0.18)
        let enter = item("回车发送",0.42,0.797,0.18)
        let message = "晚上七点到"
        let line = item(message,0.13,0.73,0.23)
        let send = item("发送",0.84,0.73,0.10)
        let post = item("发布",0.84,0.73,0.10)
        let chat = WeChatScreen.DraftTarget.chat("测试甲")
        let comment = WeChatScreen.DraftTarget.comments("32条评论")
        let start = WeChatScreen(items:[key,title,empty])
        precondition(start.emptyVoiceCode == "1234" && start.voiceTarget(code:"1234") == chat)
        precondition(start.voiceTarget(code:"4321") == nil)
        precondition(WeChatScreen(items:[key,title,empty,item("支付",0.12,0.42,0.1)]).emptyVoiceCode == nil)
        precondition(WeChatScreen(items:[key,draft,line,title]).voiceDraft(chat,text:message,code:"1234"))
        precondition(!WeChatScreen(items:[key,draft,line,title]).voiceDraft(chat,text:"晚上八点到",code:"1234"))
        precondition(!WeChatScreen(items:[key,draft,line,sheet]).voiceDraft(chat,text:message,code:"1234"))
        func control(_ items:[Item], _ target:WeChatScreen.DraftTarget = chat) -> WeChatScreen.DraftControl? {
            WeChatScreen(items:items).voiceControl(target,text:message,code:"1234")
        }
        let tap = control([key,pending,line,title,send])!
        let publish = control([key,pending,line,sheet,post],comment)!
        precondition(tap.agrees(with:tap) && !tap.agrees(with:publish))
        precondition(!tap.agrees(with:.button("发送",CGPoint(x:0.92,y:0.76))))
        precondition(control([key,enter,line,title]) == .keyboard)
        precondition(control([key,pending,line,title]) == nil)
        precondition(control([key,draft,line,title,send]) == nil)
        precondition(control([key,pending,line,title,post]) == nil)
        precondition(control([key,enter,line,title,post]) == nil)
        precondition(control([key,pending,line,title,send,post]) == nil)
        precondition(control([key,pending,line,title,item("发送",0.84,0.73,0.1,0.5)]) == nil)
        precondition(control([key,pending,line,send]) == nil)
        precondition(control([key,pending,line,sheet,send],chat) == nil)
        precondition(control([key,pending,line,item("测试乙",0.435,0.087,0.13),send]) == nil)
        print("Voice drafts, separate chat/comment confirmations and stale/ambiguous control rejection passed")
    }
}
