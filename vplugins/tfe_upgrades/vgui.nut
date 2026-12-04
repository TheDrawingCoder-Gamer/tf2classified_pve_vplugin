// CAN ONLY DISPLAY TOPLEVEL PANELS, so sadly not particularly useful
function ShowVGUIPanel(player, name, tbl, show)
{

    NetMsg.Reset()
    NetMsg.WriteString(name)
    NetMsg.WriteByte(show ? 1 : 0)
    NetMsg.WriteByte(tbl.len())
    foreach (k, v in tbl)
    {
        NetMsg.WriteString(k)
        NetMsg.WriteString(v)
    }
    NetMsg.SendUserMessage(player, "VGUIMenu", true)
}